pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The weather, now and for a week: wttr.in for today and the next days, Open-Meteo for those after. The place is the city
// from the settings, else roughly where the network address is.
Singleton {
    id: root

    readonly property var options: Config.options?.bar?.weather ?? null
    readonly property bool enabled: Config.ready && (options?.enable ?? false)
    readonly property bool useUSCS: options?.useUSCS ?? false       // Fahrenheit, miles, inches
    readonly property string city: (options?.city ?? "").trim()

    // what everybody shows; the last answer until the first fresh one arrives
    property var data: ({ temp: "--°C", tempFeelsLike: "--°C", wCode: "113", city: "City", humidity: "0%", wind: "0 km/h", windDir: "N", precip: "0 mm", visib: "10 km", press: "1013 hPa", uv: "0", sunrise: "--:--", sunset: "--:--" })
    property bool fresh: false
    FileView {
        id: kept
        path: Directories.home + "/.cache/umbra-weather.json"; printErrors: false
        onLoaded: { try { const d = JSON.parse(text()); if (d?.temp && !root.fresh) root.data = d } catch (e) {} }
    }

    // wttr.in says "-0" just below freezing
    function degrees(v: var): real { return Number(v ?? 0) || 0 }
    function isNightNow(): bool { const h = new Date().getHours(); return h < 6 || h >= 18 }

    // Every code the service can send: its name, its sign, and how much cloud, rain, snow, storm and fog the sky gets.
    // One table for all of it, so the words, the sign and the sky always say the same.
    readonly property var kinds: {
        const t = {}, add = (codes, name, icon, cloud, rain, snow, storm, fog) => { for (const c of codes) t[c] = { name: name, icon: icon, cloud: cloud, rain: rain ?? 0, snow: snow ?? 0, storm: storm ?? 0, fog: fog ?? 0 } }
        add([113], "Clear", "clear_day", 0)
        add([116], "Partly cloudy", "partly_cloudy_day", 0.45)
        add([119], "Cloudy", "cloud", 0.75)
        add([122], "Overcast", "cloud", 1)
        add([143, 248, 260], "Fog", "foggy", 0.3, 0, 0, 0, 1)
        // somewhere around, but not here
        add([176], "Rain nearby", "cloud", 0.75)
        add([179], "Snow nearby", "cloud", 0.75)
        add([182, 185], "Sleet nearby", "cloud", 0.75)
        add([200], "Thunder nearby", "cloud", 0.9)
        add([263, 266], "Drizzle", "rainy", 0.85, 0.3)
        add([293, 296, 353], "Light rain", "rainy", 0.85, 0.4)
        add([299, 302], "Rain", "rainy", 0.85, 0.7)
        add([305, 308, 356, 359], "Heavy rain", "rainy", 0.95, 1)
        add([281, 284, 311, 314, 317, 320, 362, 365], "Sleet", "weather_mix", 0.85, 0.5, 0.35)
        add([350, 374, 377], "Hail", "weather_hail", 0.85, 0.6, 0.35)
        add([323, 326, 368], "Light snow", "weather_snowy", 0.85, 0, 0.45)
        add([227, 329, 332, 371], "Snow", "weather_snowy", 0.85, 0, 0.7)
        add([230, 335, 338], "Heavy snow", "weather_snowy", 0.95, 0, 1)
        add([386], "Thunderstorm", "thunderstorm", 0.9, 0.4, 0, 1)
        add([389], "Thunderstorm", "thunderstorm", 0.95, 1, 0, 1)
        add([392, 395], "Thunder and snow", "thunderstorm", 0.95, 0, 0.7, 1)
        return t
    }
    function kind(code: var): var { return kinds[parseInt(code)] ?? kinds[119] }
    function icon(code: var, night: bool): string {
        const i = kind(code).icon
        return !night ? i : i === "clear_day" ? "clear_night" : i === "partly_cloudy_day" ? "partly_cloudy_night" : i
    }
    // "Patchy rain" means: maybe, somewhere. Now it only counts when some has fallen here, later on when it is likely.
    readonly property var maybe: ({ 176: 296, 263: 266, 293: 296, 299: 302, 305: 308, 182: 317, 185: 281, 179: 326, 200: 386 })
    function nowCode(code: var, fallen: real): string { const c = parseInt(code); return String(maybe[c] ? (fallen > 0 ? maybe[c] : c < 210 ? c : 176) : c || 119) }
    function laterCode(code: var, chance: real): string { const c = parseInt(code); return String(maybe[c] ? (chance >= 50 ? maybe[c] : 116) : c || 119) }

    // ---- asking. Every question has a number, and an answer to an older one is not listened to: the city may have changed.
    property int turn: 0
    property int failures: 0
    function ask(url: string, then: var): void { question.createObject(root, { url, then, turn }) }
    Component {
        id: question
        Process {
            id: q
            required property string url
            required property int turn
            required property var then
            running: true
            command: ["curl", "-sfL", "--max-time", "15", url]
            stdout: StdioCollector {
                onStreamFinished: {
                    let answer = null
                    try { answer = JSON.parse(text) } catch (e) {}
                    if (q.turn === root.turn) q.then(answer)
                }
            }
            onExited: destroy(1000)
        }
    }
    function refresh(): void { if (!enabled) return; turn++; if (place) forecast(); else locate() }
    // the network is often not there yet right after signing in
    function later(why: string): void { console.warn("[Weather]", why); if (++failures <= 3) again.restart() }
    Timer { id: again; interval: 5000; onTriggered: root.refresh() }
    Timer { interval: Math.max(1, root.options?.fetchInterval || 10) * 60000; running: root.enabled; repeat: true; triggeredOnStart: true; onTriggered: { root.failures = 0; root.refresh() } }
    onUseUSCSChanged: refresh()
    onCityChanged: { place = null; extraDays = []; failures = 0; refresh() }

    // ---- where
    property var place: null                // { lat, lon, name }
    function here(lat: real, lon: real, name: string, region: string): void { place = { lat, lon, name: region ? name + ", " + region : name }; forecast() }
    function locate(): void {
        if (city === "") return byAddress()
        ask("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(city.split(",")[0].trim()), a => {
            const r = a?.results?.[0]
            if (r) here(r.latitude, r.longitude, r.name, r.admin1)
            else { console.warn("[Weather] no place called", city); byAddress() }
        })
    }
    function byAddress(): void {
        ask("http://ip-api.com/json/?fields=lat,lon,city,regionName", a => {
            if (a?.lat && a?.lon) return here(a.lat, a.lon, a.city, a.regionName)
            ask("https://ipwho.is/", b => { if (b?.latitude && b?.longitude) here(b.latitude, b.longitude, b.city, b.region); else later("no idea where this is") })
        })
    }

    // ---- today and the next days
    function forecast(): void {
        ask("https://wttr.in/" + encodeURIComponent(place.name.split(",")[0].trim()) + "?format=j1", a => {
            if (a?.current_condition?.[0] && a.weather?.length) take(a.current_condition[0], a.weather.slice(0, 3)); else later("no answer from wttr.in")
        })
    }
    function likely(h: var): string { return laterCode(h?.weatherCode, Math.max(h?.chanceofrain ?? 0, h?.chanceofsnow ?? 0, h?.chanceofthunder ?? 0)) }
    function take(now: var, days: var): void {
        const us = useUSCS, unit = us ? "°F" : "°C", sun = days[0].astronomy?.[0]
        const steps = []                    // three hours each
        for (const d of days) for (const h of d.hourly ?? [])
            steps.push({ day: d.date, hour: Math.floor(h.time / 100), temp: degrees(us ? h.tempF : h.tempC), feels: us ? h.FeelsLikeF : h.FeelsLikeC, code: likely(h), rain: Number(h.chanceofrain ?? 0),
                         humidity: Number(h.humidity ?? 0), wind: Math.round((us ? h.windspeedMiles : h.windspeedKmph) ?? 0) })
        // the one we are in comes first
        const hour = new Date().getHours(), first = Math.max(0, steps.findIndex(s => s.day !== days[0].date || s.hour + 3 > hour))
        const daily = days.map(d => ({ date: d.date, high: degrees(us ? d.maxtempF : d.maxtempC), low: degrees(us ? d.mintempF : d.mintempC), code: likely(d.hourly?.[4]) }))
        data = {
            city: place.name, wCode: nowCode(now.weatherCode, Number(now.precipMM ?? 0)), uv: now.uvIndex ?? "0", humidity: (now.humidity ?? 0) + "%", windDir: now.winddir16Point ?? "N",
            temp: degrees(us ? now.temp_F : now.temp_C) + unit, tempFeelsLike: degrees(us ? now.FeelsLikeF : now.FeelsLikeC) + unit, high: daily[0].high + "°", low: daily[0].low + "°",
            wind: us ? (now.windspeedMiles ?? 0) + " mph" : (now.windspeedKmph ?? 0) + " km/h", precip: us ? (now.precipInches ?? 0) + " in" : (now.precipMM ?? 0) + " mm",
            visib: us ? (now.visibilityMiles ?? 0) + " mi" : (now.visibility ?? 0) + " km", press: us ? (now.pressureInches ?? 0) + " inHg" : (now.pressure ?? 0) + " hPa",
            sunrise: sun?.sunrise ?? "--:--", sunset: sun?.sunset ?? "--:--", steps, hourly: steps.slice(first, first + 8), daily
        }
        fresh = true; failures = 0
        kept.setText(JSON.stringify(data))
        week()
    }

    // ---- the days wttr.in does not have, in the same shape and with its codes
    property var extraDays: []
    // WMO code 4677, up to and with
    readonly property var wmo: [[0, "113"], [2, "116"], [3, "122"], [48, "248"], [57, "266"], [67, "296"], [77, "338"], [82, "302"], [86, "338"], [99, "389"]]
    function fromWmo(c: int): string { return wmo.find(w => c <= w[0])?.[1] ?? "119" }
    function week(): void {
        const units = useUSCS ? "&temperature_unit=fahrenheit&wind_speed_unit=mph" : "&wind_speed_unit=kmh"
        ask(`https://api.open-meteo.com/v1/forecast?latitude=${place.lat}&longitude=${place.lon}&forecast_days=16&timezone=auto${units}`
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max"
            + "&hourly=weather_code,temperature_2m,apparent_temperature,relative_humidity_2m,precipitation_probability,wind_speed_10m", a => {
            const d = a?.daily, h = a?.hourly, whole = v => degrees(Math.round(v ?? 0))
            if (!d?.time || !h?.time) return console.warn("[Weather] no answer from Open-Meteo")
            const known = data.daily.map(k => k.date), steps = {}
            h.time.forEach((t, k) => {
                if (k % 3 !== 0 || h.temperature_2m[k] === null) return
                const day = t.slice(0, 10), list = steps[day] ?? (steps[day] = [])
                list.push({ day, hour: Number(t.slice(11, 13)), temp: whole(h.temperature_2m[k]), feels: whole(h.apparent_temperature[k]), code: fromWmo(h.weather_code[k]), rain: h.precipitation_probability[k] ?? 0,
                            humidity: h.relative_humidity_2m[k] ?? 0, wind: Math.round(h.wind_speed_10m[k] ?? 0) })
            })
            extraDays = d.time.map((date, i) => ({ date, high: whole(d.temperature_2m_max[i]), low: whole(d.temperature_2m_min[i]), code: fromWmo(d.weather_code[i]), pop: d.precipitation_probability_max[i] ?? 0,
                                                   wind: Math.round(d.wind_speed_10m_max[i] ?? 0), steps: steps[date] ?? [] })).filter(e => !known.includes(e.date) && e.date > known[0])
        })
    }
}
