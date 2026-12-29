.pragma library

// "10 km in miles", "72f to c", "1.5 h in min", "20% of 80": what the launcher works out besides plain sums.

// a unit's size in the first one of its kind
var KINDS = [
    { m: [1, "metre", "metres", "meter", "meters"], km: [1000, "kilometre", "kilometres", "kilometer", "kilometers", "kms"], cm: [0.01, "centimetre", "centimetres", "centimeter", "centimeters"], mm: [0.001, "millimetre", "millimetres", "millimeter", "millimeters"],
      mi: [1609.344, "mile", "miles"], yd: [0.9144, "yard", "yards"], ft: [0.3048, "foot", "feet"], "in": [0.0254, "inch", "inches"], nmi: [1852] },
    { kg: [1, "kilo", "kilos", "kilogram", "kilograms", "kgs"], g: [0.001, "gram", "grams"], mg: [1e-6, "milligram", "milligrams"], t: [1000, "tonne", "tonnes"], lb: [0.45359237, "lbs", "pound", "pounds"], oz: [0.028349523125, "ounce", "ounces"], st: [6.35029318, "stone", "stones"] },
    { l: [1, "litre", "litres", "liter", "liters"], ml: [0.001, "millilitre", "millilitres", "milliliter", "milliliters"], dl: [0.1], cl: [0.01], gal: [3.785411784, "gallon", "gallons"], qt: [0.946352946, "quart", "quarts"], pt: [0.473176473, "pint", "pints"],
      cup: [0.2365882365, "cups"], floz: [0.0295735295625], tbsp: [0.01478676478125, "tablespoon", "tablespoons"], tsp: [0.00492892159375, "teaspoon", "teaspoons"] },
    { "km/h": [1, "kmh", "kph"], mph: [1.609344], "m/s": [3.6, "ms"], kn: [1.852, "knot", "knots"] },
    { s: [1, "sec", "secs", "second", "seconds"], min: [60, "mins", "minute", "minutes"], h: [3600, "hr", "hrs", "hour", "hours"], d: [86400, "day", "days"], wk: [604800, "week", "weeks"], yr: [31557600, "year", "years"] },
    { B: [1, "byte", "bytes"], kB: [1e3, "kb"], MB: [1e6, "mb"], GB: [1e9, "gb"], TB: [1e12, "tb"], KiB: [1024, "kib"], MiB: [1048576, "mib"], GiB: [1073741824, "gib"], TiB: [1099511627776, "tib"], Mbit: [125000, "mbit"], Gbit: [125000000, "gbit"] },
    { "m²": [1, "m2", "sqm"], "km²": [1e6, "km2"], "ft²": [0.09290304, "ft2", "sqft"], ha: [10000, "hectare", "hectares"], acre: [4046.8564224, "acres", "ac"] },
    { kWh: [1, "kwh"], Wh: [0.001, "wh"], kJ: [1 / 3600, "kj"], kcal: [0.0011622222222, "cal", "calories"] }
]
var HEAT = { c: "°C", "°c": "°C", celsius: "°C", f: "°F", "°f": "°F", fahrenheit: "°F", k: "K", kelvin: "K" }

function find(word) {
    for (var i = 0; i < KINDS.length; i++) for (var u in KINDS[i]) if (u === word) return { kind: i, unit: u, size: KINDS[i][u][0] }
    var low = word.toLowerCase()
    for (i = 0; i < KINDS.length; i++) for (u in KINDS[i]) if (u.toLowerCase() === low || KINDS[i][u].indexOf(low) > 0) return { kind: i, unit: u, size: KINDS[i][u][0] }
    return null
}
// four figures that matter, no tail of noughts
function tidy(n) {
    if (n === 0) return "0"
    var a = Math.abs(n)
    if (a >= 1e15 || a < 1e-6) return n.toExponential(3)
    return String(Number(n.toFixed(Math.max(0, Math.min(8, 3 - Math.floor(Math.log(a) / Math.LN10))))))
}
function number(t) { return Number(t.replace(",", ".")) }

// { left, right, copy } or null
function work(text) {
    var m = /^(-?\d+(?:[.,]\d+)?)\s*%\s*(of|off)\s*(-?\d+(?:[.,]\d+)?)$/i.exec(text.trim())
    if (m) {
        var part = number(m[1]) / 100 * number(m[3]), r = tidy6(m[2].toLowerCase() === "of" ? part : number(m[3]) - part)
        return { left: m[1] + "% " + m[2].toLowerCase() + " " + m[3], right: r, copy: r }
    }
    m = /^(-?\d+(?:[.,]\d+)?)\s*([a-z°²\/]+[23]?)\s+(?:in|to|as|=)\s+([a-z°²\/]+[23]?)$/i.exec(text.trim())
    if (!m) return null
    var n = number(m[1]), ta = HEAT[m[2].toLowerCase()], tb = HEAT[m[3].toLowerCase()]
    if (ta && tb) {
        var c = ta === "°F" ? (n - 32) / 1.8 : ta === "K" ? n - 273.15 : n
        var t = tidy6(tb === "°F" ? c * 1.8 + 32 : tb === "K" ? c + 273.15 : c)
        return { left: m[1] + " " + ta, right: t + " " + tb, copy: t }
    }
    var a = find(m[2]), b = find(m[3])
    if (!a || !b || a.kind !== b.kind) return null
    var v = tidy(n * a.size / b.size)
    return { left: m[1] + " " + a.unit, right: v + " " + b.unit, copy: v }
}
function tidy6(n) { return String(Number(n.toFixed(2))) }
