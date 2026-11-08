const assert = require("assert")
const Model = require("../Model.js")

assert.strictEqual(Model.formatBytes(0), "0 B")
assert.strictEqual(Model.formatBytes(512), "512 KiB")
assert.strictEqual(Model.formatBytes(500 * 1024), "500.0 MiB")
assert.strictEqual(Model.formatBytes(2048 * 1024), "2.00 GiB")
assert.strictEqual(Model.formatPercent(42.56), "42.6%")
assert.strictEqual(Model.clamp(150, 0, 100), 100)

console.log("All task-health Model.js tests passed")
