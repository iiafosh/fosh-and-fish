// node tests/turn_test.mjs : Settings -> Phone screen in a browser (the "turn" script of assets/web/shell.html).
// Rotates the canvas's corners the way CSS does and checks that a touch there reaches the engine as that same corner.
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import vm from 'node:vm';

const code = readFileSync(new URL('../assets/web/shell.html', import.meta.url), 'utf8').match(/<script id="turn">([\s\S]*?)<\/script>/)[1];

function page(w, h, angle) {
	class MouseEvent { constructor(x, y) { this._x = x; this._y = y; } get clientX() { return this._x; } get clientY() { return this._y; } }
	const canvas = { style: {}, getBoundingClientRect: () => ({ width: w, height: h }) };
	const win = { MouseEvent, screen: { orientation: { angle } }, addEventListener() {}, DOMRect: class { constructor(x, y, a, b) { Object.assign(this, { x, y, width: a, height: b }); } } };
	Object.defineProperty(win, 'innerWidth', { configurable: true, get: () => w });
	Object.defineProperty(win, 'innerHeight', { configurable: true, get: () => h });
	win.window = win;
	win.document = { getElementById: () => canvas, addEventListener() {} };
	vm.runInContext(code, vm.createContext(win));
	return { win, canvas };
}

for (const [want, w, h, angle, turned] of [
	['auto', 390, 800, 0, 0], ['up', 390, 800, 0, 0], ['side', 390, 800, 0, 90],
	['auto', 800, 390, 90, 0], ['side', 800, 390, 90, 0], ['up', 800, 390, 90, -90], ['up', 800, 390, 270, 90],
]) {
	const { win, canvas } = page(w, h, angle);
	win.fishTurn(want);
	const gw = turned ? h : w, gh = turned ? w : h;      // the size the game should get
	assert.deepEqual([win.innerWidth, win.innerHeight], [gw, gh], want);
	const r = canvas.getBoundingClientRect();
	assert.deepEqual([r.width, r.height], [gw, gh]);
	assert.equal((canvas.style.transform ?? '').match(/-?\d+/)?.[0] ?? '0', String(turned), `${want} on ${w}x${h}`);
	for (const [gx, gy] of [[0, 0], [gw, 0], [0, gh], [gw, gh], [30, 70]]) {
		const seen = turned === 90 ? [w - gy, gx] : turned ? [gy, h - gx] : [gx, gy];      // where CSS puts that point of the game
		const e = new win.MouseEvent(...seen);
		assert.deepEqual([e.clientX, e.clientY], [gx, gy], `${want} on ${w}x${h}: ${gx},${gy}`);
	}
	win.fishTurn('auto');
	assert.deepEqual([win.innerWidth, win.innerHeight], [w, h]);
}
console.log('turn_test: all PASS');
