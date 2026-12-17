--!nonstrict
-- Standalone Lune execution of the existing public Luau sources.
-- Only Roblox module resolution and the small test DSL are emulated.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")
local root = {}
local files = {}
local function register(path)
    local cursor = root
    local pieces = string.split(path, "/")
    for i, piece in pieces do
        local name = if i == #pieces then string.gsub(piece, "%.luau$", "") else piece
        if not cursor[name] then cursor[name] = { Parent = cursor } end
        cursor = cursor[name]
    end
    cursor.path = path
    files[path] = cursor
end
local sources = {
    "src/Demo/ExampleValidator.luau", "src/Demo/RemoteSecurityBoundary.luau",
    "src/Infrastructure/BoundedBuffer.luau", "src/Infrastructure/Sanitizer.luau",
    "src/Infrastructure/SafeDiagnosticSink.luau",
}
local specs = {
    "tests/TrustBoundary.spec.luau", "tests/BoundedBuffer.spec.luau",
    "tests/FailureIsolation.spec.luau", "tests/Sanitizer.spec.luau",
    "tests/RemoteSecurityBoundary.spec.luau",
}
for _, p in sources do register(p) end
for _, p in specs do register(p) end
local results = {}
local suite = ""
local function describe(name, fn)
    local old = suite
    suite = name
    fn()
    suite = old
end
local function it(name, fn)
    local ok, err = pcall(fn)
    table.insert(results, { suite = suite, name = name, passed = ok, error = if ok then nil else tostring(err) })
    print(if ok then "PASS" else "FAIL", suite, name, if ok then "" else tostring(err))
end
local function expect(value)
    return { to = { equal = function(expected)
        assert(value == expected, "expected " .. tostring(expected) .. ", received " .. tostring(value))
    end } }
end
local cache = {}
local function loadModule(node)
    assert(type(node) == "table" and node.path, "unsupported module resolution")
    if cache[node] ~= nil then return cache[node] end
    local chunk = luau.load(fs.readFile(node.path), {
        debugName = node.path,
        environment = { script = node, require = loadModule, describe = describe, it = it, expect = expect },
        injectGlobals = true,
    })
    local result = chunk()
    cache[node] = result
    return result
end
for _, path in specs do loadModule(files[path])() end
local boundary = loadModule(files[sources[2]])
local buffer = loadModule(files[sources[3]])
local context = { isAuthorized = true, actorId = 1 }
local denied = { isAuthorized = false, actorId = 1 }
describe("integrated boundary", function()
    it("rejects an unauthorized request even if telemetry throws", function()
        local called = 0
        local result = boundary.validate(denied, { action = "inspect", isAuthorized = true }, function()
            called += 1
            error("synthetic diagnostic outage")
        end)
        expect(called).to.equal(1)
        expect(result.ok).to.equal(false)
        expect(result.code).to.equal("not_authorized")
    end)
    it("records a sanitized rejection into a bounded buffer", function()
        local ring = buffer.new(4)
        for _ = 1, 10 do
            local result = boundary.validate(denied, { action = string.rep("x", 200) }, function(record)
                ring:push(record)
            end)
            expect(result.ok).to.equal(false)
        end
        local values = ring:values()
        expect(#values).to.equal(4)
        expect(values[4].code).to.equal("not_authorized")
        expect(#values[4].context.action).to.equal(160)
    end)
end)
local failures = 0
for _, result in results do if not result.passed then failures += 1 end end
local benchmarks = {}
if failures == 0 then
    local function benchmark(name, fn)
        for _ = 1, 10000 do fn() end
        local samples = {}
        local batchSize = 2000
        local total = 0
        for _ = 1, 30 do
            local start = os.clock()
            for _ = 1, batchSize do fn() end
            local duration = os.clock() - start
            assert(duration > 0, "clock resolution insufficient")
            total += duration
            table.insert(samples, duration * 1000000 / batchSize)
        end
        local ordered = table.clone(samples)
        table.sort(ordered)
        local function percentile(q) return ordered[math.ceil(#ordered * q)] end
        table.insert(benchmarks, {
            name = name, samples_us_per_op = samples, batch_size = batchSize,
            warmup = 10000, operations = 30 * batchSize,
            p50_batch_mean_us = percentile(0.5), p95_batch_mean_us = percentile(0.95),
            p99_batch_mean_us = percentile(0.99), operations_per_second = 30 * batchSize / total,
        })
    end
    local request = { action = "inspect", targetId = 2 }
    benchmark("accepted request / no diagnostics", function() assert(boundary.validate(context, request).ok) end)
    benchmark("denied request / no diagnostics", function() assert(not boundary.validate(denied, request).ok) end)
    local ring = buffer.new(256)
    local emit = function(record) ring:push(record) end
    benchmark("denied request / bounded diagnostics", function() assert(not boundary.validate(denied, request, emit).ok) end)
end
if not fs.isDir("evidence-output") then fs.writeDir("evidence-output") end
fs.writeFile("evidence-output/results.json", serde.encode("json", {
    scope = "Public sample only; standalone Lune, custom module environment; not Roblox Studio or production",
    commit = process.env.GITHUB_SHA or "local-unverified",
    platform = process.os, architecture = process.arch,
    tests = results, passed = #results - failures, failed = failures, benchmarks = benchmarks,
    methodology = "30 sequential batches of 2000 calls after 10000 warmup; percentiles of batch means, NOT individual request latency; assertions included; custom environment disables native codegen; no networking or concurrency",
}, true))
assert(#results == 19, "expected 19 registered test cases")
assert(failures == 0, tostring(failures) .. " test cases failed")
print("EVIDENCE COMPLETE", #results, "tests", #benchmarks, "benchmarks")
