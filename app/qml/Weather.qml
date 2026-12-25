import QtQuick 2.12
import "."

// Today's weather from Open-Meteo (no account, no key). Shared by the Home tile and the Today page.
Item {
    id: w
    property var mon
    property var data_: null
    property string msg: ""
    readonly property bool ok: data_ !== null
    readonly property var cur: ok ? data_.current : null
    readonly property var day: ok ? data_.daily : null
    readonly property string city: mon.cfg.city

    Timer { interval: 900000; repeat: true; running: w.mon.appActive; triggeredOnStart: true; onTriggered: w.load() }

    function getJson(u, done) {
        var x = new XMLHttpRequest()
        x.timeout = 8000
        x.onreadystatechange = function () {
            if (x.readyState !== 4) return
            var o = null
            try { o = JSON.parse(x.responseText) } catch (e) {}
            if (x.status === 200 && o) done(o)
            else msg = "Weather is unavailable right now"
        }
        x.open("GET", u); x.send()
    }
    function findCity(name) {
        if (name.trim() === "") return
        msg = "Searching..."
        getJson("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name.trim()), function (o) {
            if (!o.results || o.results.length === 0) { msg = "City not found"; return }
            var r = o.results[0]
            mon.cfg.lat = r.latitude; mon.cfg.lon = r.longitude; mon.cfg.city = r.name
            data_ = null; msg = ""
            load()
        })
    }
    function load() {
        if (mon.cfg.city === "") return
        getJson("https://api.open-meteo.com/v1/forecast?latitude=" + mon.cfg.lat + "&longitude=" + mon.cfg.lon
                + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day,precipitation"
                + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
                + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,uv_index_max,sunrise,sunset"
                + "&timezone=auto&forecast_days=4",
                function (o) { data_ = o; msg = "" })
    }

    function sky(c) {
        return c === 0 ? "Clear" : c <= 2 ? "Partly cloudy" : c === 3 ? "Cloudy" : c <= 48 ? "Fog" : c <= 57 ? "Drizzle"
             : c <= 67 ? "Rain" : c <= 77 ? "Snow" : c <= 82 ? "Showers" : c <= 86 ? "Snow showers" : "Thunderstorm"
    }
    function icon(c, isDay) {
        var night = isDay === 0 ? "-night" : ""
        var name = c === 0 ? "weather-clear" + night : c <= 2 ? "weather-few-clouds" + night : c === 3 ? "weather-overcast"
             : c <= 48 ? "weather-fog" : c <= 57 ? "weather-showers-scattered" : c <= 67 ? "weather-showers"
             : c <= 77 ? "weather-snow" : c <= 82 ? "weather-showers-scattered" : c <= 86 ? "weather-snow" : "weather-storm"
        return name + "-symbolic"      // line icons: the colour ones have a solid square behind them
    }
    function tint(c, isDay) {
        return c <= 2 ? (isDay === 0 ? "#c4b5fd" : "#fbbf24") : c <= 48 ? "#cbd5e1" : c <= 67 || (c >= 80 && c <= 82) ? "#60a5fa" : c <= 86 ? "#e2e8f0" : "#fb923c"
    }
    // the next n hours, starting with the current one
    function hours(n) {
        if (!ok) return []
        var h = data_.hourly, from = data_.current.time.substring(0, 13), out = []
        for (var i = 0; i < h.time.length && out.length < n; i++) {
            if (h.time[i].substring(0, 13) < from) continue
            out.push({ time: h.time[i].substring(11, 16), t: h.temperature_2m[i], code: h.weather_code[i], rain: h.precipitation_probability[i], isDay: h.is_day[i] })
        }
        return out
    }
}
