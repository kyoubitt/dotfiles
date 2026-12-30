pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

import qs.modules.common

Singleton {
    id: root

    readonly property bool enabled: Config.options?.bar?.weather?.enable ?? false
    // wttr.in says "-0" just below freezing
    function degrees(v): real { return Number(v ?? 0) || 0 }
    readonly property int fetchInterval: (Config.options?.bar?.weather?.fetchInterval ?? 10) * 60 * 1000
    readonly property bool useUSCS: Config.options?.bar?.weather?.useUSCS ?? false

    property var location: ({ valid: false, lat: 0, lon: 0, name: "" })

    // the last answer, read at start until the first fresh one arrives
    FileView {
        id: cacheFile
        path: Quickshell.env("HOME") + "/.cache/umbra-weather.json"
        onLoaded: {
            try {
                const d = JSON.parse(cacheFile.text());
                if (d && d.temp && root.lastUpdated === 0) root.data = d;
            } catch (e) {}
        }
    }

    property var data: ({
        uv: "0",
        humidity: "0%",
        sunrise: "--:--",
        sunset: "--:--",
        windDir: "N",
        wCode: "113",
        city: "City",
        wind: "0 km/h",
        precip: "0 mm",
        visib: "10 km",
        press: "1013 hPa",
        temp: "--°C",
        tempFeelsLike: "--°C"
    })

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

    function isNightNow(): bool {
        const h = new Date().getHours();
        return h < 6 || h >= 18;
    }

    function refineData(apiData) {
        if (!apiData?.current) return;
        
        const current = apiData.current;
        const astro = apiData.astronomy;
        
        let result = {};
        result.uv = current.uvIndex ?? "0";
        result.humidity = (current.humidity ?? 0) + "%";
        result.sunrise = astro?.sunrise ?? "--:--";
        result.sunset = astro?.sunset ?? "--:--";
        result.windDir = current.winddir16Point ?? "N";
        result.wCode = root.nowCode(current.weatherCode, Number(current.precipMM ?? 0));
        result.city = root.location.name || "Unknown";
        const today = apiData.today;
        result.high = root.useUSCS ? (today ? root.degrees(today.maxtempF) : "--") + "°" : (today ? root.degrees(today.maxtempC) : "--") + "°";
        result.low = root.useUSCS ? (today ? root.degrees(today.mintempF) : "--") + "°" : (today ? root.degrees(today.mintempC) : "--") + "°";

        if (root.useUSCS) {
            result.temp = root.degrees(current.temp_F) + "°F";
            result.tempFeelsLike = root.degrees(current.FeelsLikeF) + "°F";
            result.wind = (current.windspeedMiles ?? 0) + " mph";
            result.precip = (current.precipInches ?? 0) + " in";
            result.visib = (current.visibilityMiles ?? 0) + " mi";
            result.press = (current.pressureInches ?? 0) + " inHg";
        } else {
            result.temp = root.degrees(current.temp_C) + "°C";
            result.tempFeelsLike = root.degrees(current.FeelsLikeC) + "°C";
            result.wind = (current.windspeedKmph ?? 0) + " km/h";
            result.precip = (current.precipMM ?? 0) + " mm";
            result.visib = (current.visibility ?? 0) + " km";
            result.press = (current.pressure ?? 0) + " hPa";
        }

        // Next 24 h in 3 h steps and a 3-day outlook, from the same response.
        const days = apiData.days ?? [];
        const nowH = new Date().getHours();
        const steps = [];
        for (const d of days.slice(0, 3)) {
            for (const h of (d.hourly ?? [])) {
                const hh = Math.floor(parseInt(h.time) / 100);
                steps.push({ day: d.date, hour: hh, temp: root.degrees(root.useUSCS ? h.tempF : h.tempC), code: root.laterCode(h.weatherCode, Math.max(h.chanceofrain ?? 0, h.chanceofsnow ?? 0, h.chanceofthunder ?? 0)), rain: parseInt(h.chanceofrain ?? 0),
                             humidity: parseInt(h.humidity ?? 0), wind: Math.round(root.useUSCS ? h.windspeedMiles ?? 0 : h.windspeedKmph ?? 0), feels: root.useUSCS ? h.FeelsLikeF : h.FeelsLikeC });
            }
        }
        const todayStr = days[0]?.date ?? "";
        const from = steps.findIndex(x => x.day !== todayStr || x.hour + 3 > nowH);
        result.hourly = steps.slice(Math.max(0, from), Math.max(0, from) + 8);
        result.steps = steps;
        result.daily = days.slice(0, 3).map(d => ({
            date: d.date,
            high: root.degrees(root.useUSCS ? d.maxtempF : d.maxtempC),
            low: root.degrees(root.useUSCS ? d.mintempF : d.mintempC),
            code: (h => root.laterCode(h?.weatherCode, Math.max(h?.chanceofrain ?? 0, h?.chanceofsnow ?? 0, h?.chanceofthunder ?? 0)))(d.hourly?.[4])
        }));

        root.lastUpdated = Date.now();
        root.data = result;
        cacheFile.setText(JSON.stringify(result));      // kept for the next start, so the popup never opens on "Loading"
        console.info("[Weather] Updated:", result.temp, result.city);
        root.fetchExtra();
    }

    // Step 1: Get location from IP (primary method)
    readonly property string cityOverride: (Config.options?.bar?.weather?.city ?? "").trim()
    onCityOverrideChanged: { root.location = ({ valid: false, lat: 0, lon: 0, name: "" }); root.extraDays = []; root.getData() }
    Process {
        id: geocoder
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text).results?.[0];
                    if (r) {
                        root.location = { valid: true, lat: r.latitude, lon: r.longitude, name: r.name + (r.admin1 ? ", " + r.admin1 : "") };
                        console.info("[Weather] Location (typed):", root.location.name);
                        root.fetchWeather();
                    } else {
                        console.warn("[Weather] no place called", root.cityOverride, "; using the network address");
                        ipLocator.running = true;
                    }
                } catch (e) { ipLocator.running = true; }
            }
        }
    }

    function getLocation() {
        if (ipLocator.running || geocoder.running) return;
        if (root.cityOverride.length > 0) {
            geocoder.command = ["/usr/bin/curl", "-s", "--max-time", "10", "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(root.cityOverride.split(",")[0].trim())];
            geocoder.running = true;
            return;
        }
        console.info("[Weather] Getting location...");
        ipLocator.running = true;
    }

    // Step 2: Fetch weather using city name (more accurate than coordinates)
    function fetchWeather() {
        if (!root.location.valid || fetcher.running) return;
        
        const city = encodeURIComponent(root.location.name.split(',')[0].trim());
        const cmd = `curl -s --max-time 15 'wttr.in/${city}?format=j1' | jq '{current: .current_condition[0], astronomy: .weather[0].astronomy[0], today: .weather[0] | {maxtempC, mintempC, maxtempF, mintempF}, days: [.weather[] | {date, maxtempC, mintempC, maxtempF, mintempF, hourly: [.hourly[] | {time, tempC, tempF, weatherCode, chanceofrain, chanceofsnow, chanceofthunder, humidity, windspeedKmph, windspeedMiles, FeelsLikeC, FeelsLikeF}]}]}'`;
        fetcher.command = ["/usr/bin/bash", "-c", cmd];
        fetcher.running = true;
    }

    // days four to seven, which wttr.in does not give: Open-Meteo, mapped onto the same weather codes
    property var extraDays: []
    function wmoToWttr(c) {
        if (c === 0) return "113";
        if (c === 1 || c === 2) return "116";
        if (c === 3) return "122";
        if (c === 45 || c === 48) return "248";
        if (c >= 51 && c <= 57) return "266";
        if (c >= 61 && c <= 67) return "296";
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "338";
        if (c >= 80 && c <= 82) return "302";
        if (c >= 95) return "389";
        return "119";
    }
    function fetchExtra() {
        if (!root.location.valid || extraFetcher.running) return;
        const unit = root.useUSCS ? "&temperature_unit=fahrenheit&wind_speed_unit=mph" : "&wind_speed_unit=kmh";
        extraFetcher.command = ["/usr/bin/curl", "-s", "--max-time", "15",
            "https://api.open-meteo.com/v1/forecast?latitude=" + root.location.lat + "&longitude=" + root.location.lon
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max&hourly=temperature_2m,apparent_temperature,relative_humidity_2m,precipitation_probability,weather_code,wind_speed_10m&forecast_days=16&timezone=auto" + unit];
        extraFetcher.running = true;
    }
    Process {
        id: extraFetcher
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const all = JSON.parse(text), d = all.daily, hr = all.hourly;
                    const have = (root.data.daily ?? []).length;
                    const out = [];
                    // every third hour of that day, in the shape of data.steps
                    const stepsOf = date => {
                        const s = [];
                        for (let k = 0; k < (hr?.time?.length ?? 0); k += 3) {
                            if (!hr.time[k].startsWith(date) || hr.temperature_2m[k] === null) continue;
                            s.push({ day: date, hour: parseInt(hr.time[k].slice(11, 13)), temp: root.degrees(Math.round(hr.temperature_2m[k])), code: root.wmoToWttr(hr.weather_code[k]),
                                     rain: hr.precipitation_probability[k] ?? 0, humidity: hr.relative_humidity_2m[k] ?? 0, wind: Math.round(hr.wind_speed_10m[k] ?? 0), feels: root.degrees(Math.round(hr.apparent_temperature[k] ?? 0)) });
                        }
                        return s;
                    };
                    for (let i = have; i < d.time.length; i++)
                        out.push({ date: d.time[i], high: root.degrees(Math.round(d.temperature_2m_max[i])), low: root.degrees(Math.round(d.temperature_2m_min[i])),
                                   code: root.wmoToWttr(d.weather_code[i]), pop: d.precipitation_probability_max[i] ?? 0, wind: Math.round(d.wind_speed_10m_max[i] ?? 0), steps: stepsOf(d.time[i]) });
                    root.extraDays = out;
                } catch (e) { console.warn("[Weather] extra days failed:", e); }
            }
        }
    }

    function getData() {
        if (root.location.valid) {
            fetchWeather();
        } else {
            getLocation();
        }
    }

    // Retry timer for when network isn't ready at startup
    property int _retryCount: 0
    Timer {
        id: retryTimer
        interval: 5000  // 5 seconds between retries
        repeat: false
        onTriggered: {
            if (!root.location.valid && root._retryCount < 3) {
                root._retryCount++;
                console.info("[Weather] Retry attempt", root._retryCount);
                root.getLocation();
            }
        }
    }

    onEnabledChanged: {
        if (enabled && Config.ready) retryTimer.start();
    }
    onUseUSCSChanged: fetchWeather()

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready && root.enabled) {
                retryTimer.start();
            }
        }
    }

    // IP geolocation (ip-api.com - accurate)
    Process {
        id: ipLocator
        command: ["/usr/bin/curl", "-s", "--max-time", "10", "http://ip-api.com/json/?fields=lat,lon,city,regionName"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) {
                    console.warn("[Weather] IP location empty, trying fallback");
                    fallbackLocator.running = true;
                    return;
                }
                try {
                    const data = JSON.parse(text);
                    if (data.lat && data.lon) {
                        root.location = {
                            valid: true,
                            lat: data.lat,
                            lon: data.lon,
                            name: data.city + (data.regionName ? `, ${data.regionName}` : "")
                        };
                        console.info("[Weather] Location:", root.location.name);
                        root.fetchWeather();
                    } else {
                        fallbackLocator.running = true;
                    }
                } catch (e) {
                    console.error("[Weather] IP location error:", e.message);
                    fallbackLocator.running = true;
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                console.warn("[Weather] IP location failed, trying fallback");
                fallbackLocator.running = true;
            }
        }
    }

    // Fallback: ipwho.is
    Process {
        id: fallbackLocator
        command: ["/usr/bin/curl", "-s", "--max-time", "10", "https://ipwho.is/"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) return;
                try {
                    const data = JSON.parse(text);
                    if (data.latitude && data.longitude) {
                        root.location = {
                            valid: true,
                            lat: data.latitude,
                            lon: data.longitude,
                            name: data.city + (data.region ? `, ${data.region}` : "")
                        };
                        console.info("[Weather] Location (fallback):", root.location.name);
                        root.fetchWeather();
                    } else {
                        // Both methods failed, schedule retry
                        retryTimer.start();
                    }
                } catch (e) {
                    console.error("[Weather] Fallback location error:", e.message);
                    retryTimer.start();
                }
            }
        }
        onExited: (code) => {
            // If fallback also fails, schedule retry
            if (code !== 0 && !root.location.valid) {
                retryTimer.start();
            }
        }
    }

    // Weather fetcher
    Process {
        id: fetcher
        command: ["/usr/bin/bash", "-c", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) {
                    console.warn("[Weather] Empty response");
                    retryTimer.start();
                    return;
                }
                try {
                    root.refineData(JSON.parse(text));
                } catch (e) {
                    console.error("[Weather] Parse error:", e.message);
                    retryTimer.start();
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                console.error("[Weather] Fetch failed, code:", code);
                retryTimer.start();
            }
        }
    }

    Timer {
        id: fetchTimer
        running: root.enabled && Config.ready
        repeat: true
        interval: root.fetchInterval > 0 ? root.fetchInterval : 600000
        onTriggered: root.getData()
        onRunningChanged: {
            if (running) Qt.callLater(() => root.getData())
        }
    }

    // For the vendored iRiS weather card
    property double lastUpdated: 0
    readonly property string updatedLabel: lastUpdated > 0 ? Qt.formatTime(new Date(lastUpdated), "hh:mm") : ""
    readonly property bool stale: lastUpdated > 0 && (Date.now() - lastUpdated) > 3600000
    property bool showVisibleCity: false
    readonly property string visibleCity: data.city ?? ""
}
