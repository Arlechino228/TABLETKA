import QtQuick
import QtTest
import "../qml"
import "../qml/weather.js" as W

TestCase {
    id: tc
    name: "Weather"

    property var geo: ({ city: "Bandung", latitude: "-6.9", longitude: "107.6" })
    property var place: ({ city: "Chhindwara", locality: "Chhindwara", principalSubdivision: "Madhya Pradesh", countryName: "India" })
    readonly property var forecast: ({
        current: { temperature_2m: 28.6, weather_code: 2 },
        daily: { temperature_2m_max: [31.7], temperature_2m_min: [23.8] },
        hourly: { time: ["2026-10-23T16:00", "2026-10-23T17:00", "2026-10-23T18:00", "2026-10-23T19:00", "2026-10-23T20:00", "2026-10-23T21:00"],
                  temperature_2m: [31.2, 30.6, 29.4, 28.1, 27.5, 26.9] }
    })
    property var requested: []
    property bool failing: false

    function fakeFetch(url, done) {
        requested.push(url)
        if (failing)
            done("network down", null)
        else
            done(null, url.indexOf("geojs") >= 0 ? geo : url.indexOf("bigdatacloud") >= 0 ? place : forecast)
    }

    Component {
        id: sourceComp
        WeatherSource { fetch: tc.fakeFetch; autoRefresh: false }
    }

    function init() {
        requested = []
        failing = false
        geo = { city: "Bandung", latitude: "-6.9", longitude: "107.6" }
    }

    function test_city_from_coordinates_when_ip_has_none() {
        geo = { city: null, region: null, country: "India", latitude: "22.06", longitude: "78.94" }
        const source = createTemporaryObject(sourceComp, tc)
        source.refresh()
        compare(source.city, "Chhindwara")
        verify(requested.some(u => u.indexOf("bigdatacloud") >= 0 && u.indexOf("latitude=22.06") > 0))
    }

    function test_city_lookup_failing_falls_back_to_country() {
        geo = { city: null, region: null, country: "India", latitude: "22.06", longitude: "78.94" }
        const source = createTemporaryObject(sourceComp, tc)
        source.fetch = function(url, done) {
            if (url.indexOf("bigdatacloud") >= 0) done("down", null)
            else tc.fakeFetch(url, done)
        }
        source.refresh()
        compare(source.ok, true)
        compare(source.city, "India")
    }

    function test_no_city_lookup_when_ip_has_one() {
        const source = createTemporaryObject(sourceComp, tc)
        source.refresh()
        compare(source.city, "Bandung")
        compare(requested.some(u => u.indexOf("bigdatacloud") >= 0), false)
    }

    function test_forecast_link() {
        const source = createTemporaryObject(sourceComp, tc)
        compare(source.forecastUrl, "")
        source.refresh()
        compare(source.forecastUrl, "https://weather.com/weather/tenday/l/-6.90,107.60")
        compare(W.placeName({ locality: "Town" }, {}), "Town")
        compare(W.placeName(null, { region: "Java", country: "Indonesia" }), "Java")
        compare(W.placeName(null, null), "")
    }

    function test_glyph_conditions() {
        compare(W.glyphKind(0, 5, false, 5), "sun")
        compare(W.glyphKind(0, 0, false, 5), "cold")
        compare(W.glyphKind(0, 32, true, 5), "cold")
        compare(W.glyphKind(0, 33, true, 5), "sun")
        compare(W.glyphKind(3, -2, false, 7), "cloud")
        compare(W.glyphKind(1, 3, false, 37), "wind")
        compare(W.glyphKind(95), "rain")
        compare(W.glyphKind(66), "snow")
        compare(W.glyphKind("sleet"), "snow")
        compare(W.glyphKind("mist"), "fog")
        compare(W.glyphKind(112), "unknown")
    }

    function test_describe_codes() {
        compare(W.describe(0).text, "Clear")
        compare(W.describe(2).text, "Partly cloudy")
        compare(W.describe(3).text, "Cloudy")
        compare(W.describe(63).text, "Rain")
        compare(W.describe(95).text, "Thunderstorm")
        compare(W.describe(95).icon, "weather-storm")
        compare(W.describe(1234).text, "")
    }

    function test_current_precipitation() {
        const source = createTemporaryObject(sourceComp, tc)
        function update(current) {
            source.fetch = (url, done) => {
                if (url.includes("geojs")) {
                    done(null, geo)
                    return
                }
                verify(url.includes("&current=") && url.includes(",precipitation,rain,showers,snowfall,"))
                // The daily code must never drive the current effect.
                done(null, { current: current, daily: { weather_code: [75] } })
            }
            source.refresh()
            verify(source.ok)
            return W.effectKind(source)
        }
        for (const code of [71, 73, 75, 77, 85, 86]) {
            compare(W.describe(code).text, "Snow")
            compare(update({ weather_code: code, snowfall: 0 }), "snow")
        }
        compare(update({ weather_code: 3, snowfall: 0.1, rain: 0.2 }), "snow")
        compare(update({ weather_code: 3, showers: 0.2 }), "rain")
        compare(update({ weather_code: 95, precipitation: 0.2, snowfall: 0 }), "rain")
        compare(source.precipitation, 0.2)
        compare(update({ weather_code: 95, precipitation: 0, snowfall: 0 }), "")
        compare(update({ weather_code: 0, temperature_2m: -5, precipitation: 0 }), "")
        compare(update({ weather_code: 2, temperature_2m: -2.5, precipitation: 0,
                         rain: 0, showers: 0, snowfall: 0 }), "")
        compare(update({ weather_code: 80, rain: 0, showers: 0 }), "rain")
        compare(update({ weather_code: 3, snowfall: 0, rain: 0, showers: 0 }), "")
        compare(update({ weather_code: null }), "")
        compare(source.code, -1)
    }

    function test_weather_parses() {
        const source = createTemporaryObject(sourceComp, tc)
        source.refresh()
        compare(source.ok, true)
        compare(source.temperature, 29)
        compare(source.high, 32)
        compare(source.low, 24)
        compare(source.code, 2)
        compare(source.city, "Bandung")
    }

    function test_detailed_forecast_starts_after_current_local_time() {
        const source = createTemporaryObject(sourceComp, tc)
        const detail = Object.assign({}, forecast, {
            current: { temperature_2m: 29, apparent_temperature: 31, time: "2026-10-23T18:15",
                       weather_code: 61, rain: 0.4, snowfall: 0, wind_speed_10m: 17 },
            hourly: Object.assign({}, forecast.hourly, { precipitation_probability: [0, 0, 45, 70] }),
            daily: Object.assign({}, forecast.daily, { time: ["2026-10-23"], precipitation_probability_max: [72] })
        })
        source.fetch = (url, done) => done(null, url.includes("geojs") ? geo : detail)
        source.refresh()
        compare(source.feelsLike, 31)
        compare(source.precipitationChance, 45)
        compare(source.detailedHours[0].hour, "19")
        compare(source.detailedHours[0].chance, 70)
        compare(source.hours[0].hour, "19")
        compare(source.days[0].chance, 72)
        compare(source.wind, 17)
    }

    function test_weather_failure_keeps_last() {
        const source = createTemporaryObject(sourceComp, tc)
        source.refresh()
        failing = true
        source.refresh()
        compare(source.ok, false)
        compare(source.temperature, 29)
        compare(source.city, "Bandung")
    }

    function test_failure_schedules_retry() {
        const source = createTemporaryObject(sourceComp, tc)
        failing = true
        source.refresh()
        compare(source.retryScheduled, true)
        failing = false
        source.refresh()
        compare(source.retryScheduled, false)
    }

    function test_override_skips_geo() {
        const source = createTemporaryObject(sourceComp, tc, { override: { latitude: -7.25, longitude: 112.75, city: "Surabaya" } })
        source.refresh()
        compare(requested.some(u => u.indexOf("geojs") >= 0), false)
        compare(source.city, "Surabaya")
        verify(requested[0].indexOf("latitude=-7.25") >= 0)
    }

    function test_fahrenheit_asks_for_fahrenheit() {
        const source = createTemporaryObject(sourceComp, tc, { fahrenheit: true })
        source.refresh()
        verify(requested[requested.length - 1].indexOf("temperature_unit=fahrenheit") >= 0)
    }

    function test_changing_location_or_unit_refetches() {
        const source = createTemporaryObject(sourceComp, tc)
        source.refresh()
        const before = requested.length
        source.override = { latitude: 1, longitude: 2, city: "X" }
        compare(source.city, "X")
        source.fahrenheit = true
        compare(requested.length, before + 2)
    }

    function test_next_hours() {
        const source = createTemporaryObject(sourceComp, tc)
        source.refresh()
        compare(source.hours.length, 5)
        compare(source.hours[0].hour, "17")
        compare(source.hours[0].temperature, 31)
        compare(source.hours[4].hour, "21")
        verify(requested[requested.length - 1].indexOf("hourly=temperature_2m") >= 0)
    }

    function test_hours_missing_is_empty() {
        compare(W.nextHours(undefined, 5), [])
    }
}
