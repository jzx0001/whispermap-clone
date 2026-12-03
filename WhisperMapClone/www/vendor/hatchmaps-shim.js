/* HatchMaps polyfill for the standalone WhisperMap replica.
 *
 * The Muse-hosted version gets `globalThis.HatchMaps` injected by the
 * hosting runtime. Outside Muse it does not exist, so this file provides a
 * compatible subset backed by Leaflet + CartoDB dark tiles:
 *   - HatchMaps.isMetaMapSupported() -> { supported: boolean }
 *   - HatchMaps.mountMap(container, options) -> map-like object
 * Options honoured: places [{label, lat, lng}], center {lat, lng},
 * zoom, overlays (GeoJSON FeatureCollections with line layers),
 * onFatalError. Everything else is ignored.
 * Tiles need internet; without it the map area stays empty and the app
 * falls back to its built-in static image via onFatalError.
 */
(function () {
  "use strict";

  function tileLayer() {
    return L.tileLayer(
      "https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png",
      {
        attribution:
          '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors &copy; <a href="https://carto.com/">CARTO</a>',
        subdomains: "abcd",
        maxZoom: 20,
      }
    );
  }

  function mountMap(container, options) {
    var opts = options || {};
    try {
      if (typeof L === "undefined") throw new Error("Leaflet failed to load");
      var map = L.map(container, {
        zoomControl: false,
        attributionControl: true,
      });
      tileLayer().addTo(map);

      var bounds = [];
      var places = Array.isArray(opts.places) ? opts.places : [];
      places.forEach(function (p, i) {
        if (typeof p.lat !== "number" || typeof p.lng !== "number") return;
        var icon = L.divIcon({
          className: "wm-pin",
          html:
            '<div style="display:flex;flex-direction:column;align-items:center;">' +
            '<div style="background:#2dd4bf;color:#06231f;font-weight:800;font-size:12px;' +
            'min-width:22px;height:22px;border-radius:11px;display:flex;align-items:center;' +
            'justify-content:center;padding:0 5px;border:2px solid #fff;">' +
            (i + 1) +
            "</div>" +
            '<div style="background:rgba(0,0,0,.65);color:#fff;font-size:11px;padding:1px 6px;' +
            'border-radius:8px;margin-top:2px;white-space:nowrap;">' +
            String(p.label || "").replace(/</g, "&lt;") +
            "</div></div>",
          iconSize: [30, 44],
          iconAnchor: [15, 44],
        });
        L.marker([p.lat, p.lng], { icon: icon }).addTo(map);
        bounds.push([p.lat, p.lng]);
      });

      var overlays = Array.isArray(opts.overlays) ? opts.overlays : [];
      overlays.forEach(function (ov) {
        if (!ov || !ov.data) return;
        var layers = Array.isArray(ov.layers) ? ov.layers : [];
        var lineLayer = null;
        for (var k = 0; k < layers.length; k++) {
          if (layers[k] && layers[k].type === "line") { lineLayer = layers[k]; break; }
        }
        var paint = (lineLayer && lineLayer.paint) || {};
        var color = paint["line-color"] || "#2dd4bf";
        var width = paint["line-width"] || 5;
        var opacity =
          typeof paint["line-opacity"] === "number" ? paint["line-opacity"] : 0.9;
        var gj = L.geoJSON(ov.data, {
          style: function () {
            return { color: color, weight: width, opacity: opacity };
          },
        });
        gj.addTo(map);
        try {
          var b = gj.getBounds();
          if (b && b.isValid && b.isValid()) bounds.push(b.getSouthWest(), b.getNorthEast());
        } catch (e) { /* ignore */ }
      });

      if (bounds.length > 1) {
        map.fitBounds(bounds, { padding: [24, 24] });
      } else if (opts.center && typeof opts.center.lat === "number") {
        map.setView([opts.center.lat, opts.center.lng], opts.zoom || 12);
      } else if (bounds.length === 1) {
        map.setView(bounds[0], opts.zoom || 12);
      } else {
        map.setView([39.9042, 116.4074], 11);
      }

      return {
        _leaflet: map,
        selectPlace: function (index) {
          var p = places[index];
          if (p && typeof p.lat === "number") map.panTo([p.lat, p.lng]);
        },
      };
    } catch (err) {
      if (opts && typeof opts.onFatalError === "function") {
        try { opts.onFatalError(err); } catch (e) { /* ignore */ }
      }
      return null;
    }
  }

  globalThis.HatchMaps = {
    isMetaMapSupported: function () {
      return { supported: typeof L !== "undefined" };
    },
    mountMap: mountMap,
  };
})();
