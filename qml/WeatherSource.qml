import QtQuick
import "weather.js" as W

QtObject {
    id: source

    // {latitude, longitude, city} from the config file, or null to locate by IP.
    property var override: null
    property bool fahrenheit: false
    property bool autoRefresh: true
    property var fetch: function(url, done) {
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            if (xhr.status !== 200) {
                done("HTTP " + xhr.status, null)
                return
            }
            try {
                done(null, JSON.parse(xhr.responseText))
            } catch (e) {
                done(String(e), null)
            }
        }
        xhr.open("GET", url)
        xhr.send()
    }

    property bool ok: false
    property real temperature: NaN
    property real high: NaN
    property real low: NaN
    property real feelsLike: NaN
    property real precipitation: NaN
    property real precipitationChance: NaN
    property real rain: NaN
    property real showers: NaN
    property real snow: NaN
    property bool daylight: false
    property real wind: NaN
    property real humidity: NaN
    property string sunrise: ""
    property string sunset: ""
    function searchCity(name, done) {
        fetch("https://geocoding-api.open-meteo.com/v1/search?count=5&name=" + encodeURIComponent(name), (error, response) => {
            const results = (response?.results || []).filter(place => typeof place.latitude === "number" && typeof place.longitude === "number")
            done(error, results)
        })
    }
    property var days: []
    property var detailedHours: []
    property int requestId: 0

    function measurement(value) {
        return typeof value === "number" && isFinite(value) ? value : NaN
    }
    property int code: -1
    property string city: ""
    // Where the forecast is for, for the link to a full forecast; NaN until known.
    property real latitude: NaN
    property real longitude: NaN
    readonly property string forecastUrl: isNaN(latitude) ? "" : W.forecastUrl(latitude, longitude)
    // [{hour: "17", temperature: 31}, ...] for the next 5 hours.
    property var hours: []
    readonly property bool retryScheduled: retry.running

    onOverrideChanged: refresh(true)
    onFahrenheitChanged: refresh(true)

    property bool suspended: false
    property double lastRequest: 0
    readonly property int refreshInterval: 15 * 60 * 1000
    onSuspendedChanged: {
        if (suspended) {
            retry.stop()
            ++requestId
        }
    }

    function refresh(force) {
        if (force)
            lastRequest = 0
        if (suspended)
            return
        lastRequest = Date.now()
        const request = ++requestId
        if (override) {
            loadForecast(override.latitude, override.longitude, override.city, request)
            return
        }
        fetch("https://get.geojs.io/v1/ip/geo.json", function(err, geo) {
            if (request !== requestId)
                return
            if (err || !geo) {
                failed()
                return
            }
            const lat = Number(geo.latitude), lon = Number(geo.longitude)
            if (geo.city) {
                loadForecast(lat, lon, geo.city, request)
                return
            }
            // Some IP ranges come without a city; name the place from its coordinates instead.
            fetch(W.placeUrl(lat, lon), function(err2, place) {
                if (request === requestId)
                    loadForecast(lat, lon, W.placeName(err2 ? null : place, geo), request)
            })
        })
    }

    function loadForecast(lat, lon, place, request) {
        const url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat + "&longitude=" + lon
                  + "&current=temperature_2m,apparent_temperature,weather_code,precipitation,rain,showers,snowfall,wind_speed_10m,relative_humidity_2m,is_day"
                  + "&daily=temperature_2m_max,temperature_2m_min,weather_code,precipitation_probability_max,sunrise,sunset"
                  + "&timezone=auto&forecast_days=7&hourly=temperature_2m,weather_code,precipitation_probability"
                  + (fahrenheit ? "&temperature_unit=fahrenheit" : "")
        fetch(url, function(err, data) {
            if (request !== requestId)
                return
            if (err || !data || !data.current || !data.daily) {
                failed()
                return
            }
            temperature = Math.round(measurement(data.current.temperature_2m))
            code = Number.isInteger(data.current.weather_code) ? data.current.weather_code : -1
            high = Math.round(measurement(data.daily.temperature_2m_max?.[0]))
            low = Math.round(measurement(data.daily.temperature_2m_min?.[0]))
            const hourly = data.hourly || {}
            const daily = data.daily
            const times = hourly.time || []
            const start = data.current.time ? times.findIndex(time => time > data.current.time) : 1
            detailedHours = start < 0 ? [] : times.slice(start, start + 8).map((time, index) => {
                const offset = index + start
                return { hour: time.slice(11, 13), temperature: Math.round(measurement(hourly.temperature_2m?.[offset])),
                    code: measurement(hourly.weather_code?.[offset]), chance: measurement(hourly.precipitation_probability?.[offset]) }
            })
            hours = detailedHours.slice(0, 5).map(hour => ({hour: hour.hour, temperature: hour.temperature}))
            feelsLike = measurement(data.current.apparent_temperature)
            precipitation = measurement(data.current.precipitation)
            rain = measurement(data.current.rain)
            showers = measurement(data.current.showers)
            snow = measurement(data.current.snowfall)
            daylight = data.current.is_day === 1
            wind = measurement(data.current.wind_speed_10m)
            humidity = measurement(data.current.relative_humidity_2m)
            sunrise = daily.sunrise?.[0]?.slice(11, 16) || ""
            sunset = daily.sunset?.[0]?.slice(11, 16) || ""
            const currentHour = data.current.time ? data.current.time.slice(0, 13) : ""
            const nowIndex = currentHour ? times.findIndex(time => time.slice(0, 13) === currentHour) : 0
            precipitationChance = measurement(hourly.precipitation_probability?.[nowIndex])
            days = (daily.time || []).map((date, index) => ({
                date: date, high: measurement(daily.temperature_2m_max?.[index]), low: measurement(daily.temperature_2m_min?.[index]),
                code: measurement(daily.weather_code?.[index]), chance: measurement(daily.precipitation_probability_max?.[index])
            }))
            city = place
            latitude = lat
            longitude = lon
            ok = true
            retry.stop()
        })
    }

    function failed() {
        ok = false
        if (!suspended && !retry.running)
            retry.start()
    }

    // One quick retry after a failure (e.g. Wi-Fi still connecting after login).
    property Timer retry: Timer {
        interval: 60000
        onTriggered: source.refresh()
    }

    property Timer refresher: Timer {
        interval: source.refreshInterval
        repeat: true
        triggeredOnStart: true
        running: source.autoRefresh && !source.suspended
        onTriggered: if (Date.now() - source.lastRequest >= source.refreshInterval) source.refresh()
    }
}
