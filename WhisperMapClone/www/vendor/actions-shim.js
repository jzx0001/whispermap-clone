/* Standalone actions shim for the WhisperMap replica.
 *
 * In Muse the client POSTs {action, args} to ./actions and the hosted
 * server runs server/src/actions.ts. Outside Muse there is no ./actions,
 * so this file intercepts those POSTs and implements the same nine
 * actions in the browser:
 *   - searchPlaces: Nominatim (OpenStreetMap, public, CORS *)
 *   - planRoute:    OSRM public router (CORS *)
 *   - assistantChat: offline local replies; if the user stores an
 *     OpenAI-compatible key in localStorage (wm_ai_key, optional
 *     wm_ai_base / wm_ai_model) it calls that API instead.
 *   - list/add/delete favorites, list/add/clear trips: localStorage.
 * Response envelope matches what @hatch/space-sdk/client expects:
 * success -> HTTP 200 {"data": ...}; action error -> HTTP 400
 * {"error": "<short plain message>"}.
 * Nothing here phones home to Muse or to the original WhisperMap vendor.
 */
(function () {
  "use strict";

  var NOMINATIM = "https://nominatim.openstreetmap.org/search";
  var OSRM = "https://router.project-osrm.org/route/v1";

  function maneuverText(type, modifier, road) {
    var onto = road ? "，进入" + road : "";
    var ontoRoad = road ? "，沿" + road + "继续" : "";
    if (type === "depart") return road ? "出发，沿" + road + "行驶" : "出发";
    if (type === "arrive") return "到达目的地";
    if (type === "roundabout" || type === "rotary") return "进入环岛" + onto;
    if (type === "merge") return "汇入" + (road || "主路");
    if (type === "on ramp") return "驶入匝道" + onto;
    if (type === "off ramp") return "驶出匝道" + onto;
    if (type === "fork") {
      if (modifier === "left") return "在岔路口靠左" + onto;
      if (modifier === "right") return "在岔路口靠右" + onto;
      return "经过岔路口" + onto;
    }
    if (type === "end of road") {
      if (modifier === "left") return "到道路尽头左转" + onto;
      if (modifier === "right") return "到道路尽头右转" + onto;
      return "到道路尽头" + onto;
    }
    if (type === "continue" || type === "new name")
      return road ? "继续沿" + road + "行驶" : "继续直行";
    switch (modifier) {
      case "left": return "左转" + onto;
      case "right": return "右转" + onto;
      case "slight left": return "稍向左转" + onto;
      case "slight right": return "稍向右转" + onto;
      case "sharp left": return "急左转" + onto;
      case "sharp right": return "急右转" + onto;
      case "uturn": return "掉头" + onto;
      case "straight": return "直行" + ontoRoad;
      default: return road ? "沿" + road + "行驶" : "继续行驶";
    }
  }

  function arrowFor(type, modifier) {
    if (type === "depart") return "↑";
    if (type === "arrive") return "◎";
    if (type === "roundabout" || type === "rotary") return "↻";
    if (modifier === "left") return "←";
    if (modifier === "right") return "→";
    if (modifier === "slight left") return "↖";
    if (modifier === "slight right") return "↗";
    if (modifier === "sharp left") return "↩";
    if (modifier === "sharp right") return "↪";
    if (modifier === "uturn") return "↩";
    return "↑";
  }

  function store(key, fallback) {
    try {
      var raw = localStorage.getItem(key);
      if (!raw) return fallback;
      return JSON.parse(raw);
    } catch (e) {
      return fallback;
    }
  }
  function saveStore(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)); } catch (e) { /* ignore */ }
  }
  function nextId() {
    var n = store("wm_seq_v1", 0) + 1;
    saveStore("wm_seq_v1", n);
    return n;
  }

  function offlineChatReply(message, history) {
    var m = (message || "").trim();
    if (/去哪|推荐|玩|吃|逛|景点|好玩/.test(m)) {
      return "小语现在是离线模式，只能陪你简单聊聊。想去哪玩的话，直接在上面搜地点名就行，比如故宫博物院、颐和园、北京南站，搜到点一下就能规划路线。想要完整 AI 对话的话，填一个 OpenAI 兼容的 Key 就能用（存在本机，不上传）。";
    }
    if (/路况|堵|封路|事故/.test(m)) {
      return "实时路况我现在查不到，离线模式看不到封路和拥堵。出发前最好在地图上看一眼路线，有红绿灯和拥堵提示的那种。";
    }
    if (/怎么走|路线|导航|多远|多久/.test(m)) {
      return "规划路线很简单：在上面输入目的地搜一下，点一个结果就能看到距离、时间和每一步怎么走，还能点开始导航听语音播报，全免费。";
    }
    if (/你好|在吗|hi|hello/i.test(m)) {
      return "在呢，我是小语，你的免费导航助手。想去哪儿直接说，或者在上面搜地点，我帮你规划路线、报每一步怎么走。";
    }
    return "收到，我是小语。离线模式下我只能做简单回答：搜地点、规划路线、语音导航这些功能都能直接用。想聊路线和出行的话，告诉我目的地，我帮你看看怎么走。";
  }

  async function chatWithKey(message, history) {
    var key = null, base = null, model = null;
    try {
      key = localStorage.getItem("wm_ai_key") || null;
      base = localStorage.getItem("wm_ai_base") || "https://api.openai.com/v1";
      model = localStorage.getItem("wm_ai_model") || "gpt-4o-mini";
    } catch (e) { /* ignore */ }
    if (!key) return null;
    var sys =
      "你是一个免费导航 App 里的 AI 出行助手，名字叫小语。你正在陪用户出行：帮他选目的地、解释路线、提醒路况常识、推荐沿途停靠。用简短、口语化、亲切的中文回答，一般不超过 120 字。不要编造实时路况、封路、价格等你不知道的事实；不知道就直说不知道，并建议他在地图上确认。";
    var messages = [{ role: "system", content: sys }];
    (history || []).forEach(function (h) {
      messages.push({ role: h.role === "user" ? "user" : "assistant", content: h.text });
    });
    messages.push({ role: "user", content: message });
    var res = await fetch(base.replace(/\/$/, "") + "/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer " + key,
      },
      body: JSON.stringify({ model: model, messages: messages, temperature: 0.7 }),
    });
    if (!res.ok) throw new Error("AI 服务返回异常，请检查 Key 是否有效");
    var data = await res.json();
    var text =
      data && data.choices && data.choices[0] && data.choices[0].message
        ? data.choices[0].message.content
        : "";
    return String(text || "").trim() || "小语刚才走神了，再问我一次吧。";
  }

  var handlers = {
    searchPlaces: async function (args) {
      var q = String((args && args.query) || "").trim();
      if (!q) throw new Error("先输入一个地点名再搜索");
      var url =
        NOMINATIM +
        "?q=" + encodeURIComponent(q) +
        "&format=json&limit=8&accept-language=zh&addressdetails=0";
      var res = await fetch(url, { headers: { Accept: "application/json" } });
      if (!res.ok) throw new Error("地点搜索暂时不可用，请稍后再试");
      var data = await res.json();
      var places = (Array.isArray(data) ? data : [])
        .map(function (d) {
          return {
            name:
              typeof d.name === "string" && d.name
                ? d.name
                : typeof d.display_name === "string"
                  ? d.display_name.split(",")[0] || ""
                  : "",
            displayName: typeof d.display_name === "string" ? d.display_name : "",
            lat: Number(d.lat),
            lng: Number(d.lon),
            type: typeof d.type === "string" ? d.type : "",
          };
        })
        .filter(function (p) {
          return p.name && Number.isFinite(p.lat) && Number.isFinite(p.lng);
        });
      return { places: places };
    },

    planRoute: async function (args) {
      var profile =
        args.mode === "driving" ? "driving" : args.mode === "walking" ? "foot" : "bike";
      var url =
        OSRM + "/" + profile + "/" + args.originLng + "," + args.originLat + ";" +
        args.destLng + "," + args.destLat +
        "?overview=full&geometries=geojson&steps=true";
      var res = await fetch(url);
      if (!res.ok) throw new Error("路线规划暂时不可用，请稍后再试");
      var data = await res.json();
      var route = data && data.routes && data.routes[0];
      if (!route) throw new Error("没有找到可行的路线，换个目的地试试");
      var coords = route.geometry.coordinates.map(function (c) {
        return { lat: c[1], lng: c[0] };
      });
      var rawSteps = [];
      (route.legs || []).forEach(function (l) {
        (l.steps || []).forEach(function (s) { rawSteps.push(s); });
      });
      var steps = rawSteps.map(function (s) {
        return {
          instruction: maneuverText(s.maneuver.type, s.maneuver.modifier, s.name || ""),
          arrow: arrowFor(s.maneuver.type, s.maneuver.modifier),
          road: s.name || "",
          distanceM: s.distance,
          lat: s.maneuver.location[1],
          lng: s.maneuver.location[0],
        };
      });
      return {
        distanceM: route.distance,
        durationS: route.duration,
        coords: coords,
        steps: steps,
      };
    },

    assistantChat: async function (args) {
      var msg = String((args && args.message) || "").trim();
      if (!msg) throw new Error("先说点什么吧");
      try {
        var reply = await chatWithKey(msg, args.history || []);
        if (reply) return { reply: reply };
      } catch (e) {
        return {
          reply:
            "小语连 AI 服务失败了（" + (e && e.message ? e.message : "网络问题") +
            "），先用离线模式陪你：搜地点、规划路线、语音导航都能直接用。想恢复完整对话就检查一下存在本机的 Key。",
        };
      }
      return { reply: offlineChatReply(msg, args.history || []) };
    },

    listFavorites: async function () {
      var rows = store("wm_favorites_v1", []);
      rows = rows.slice().sort(function (a, b) { return b.id - a.id; }).slice(0, 50);
      return { favorites: rows };
    },
    addFavorite: async function (args) {
      var rows = store("wm_favorites_v1", []);
      var id = nextId();
      rows.push({
        id: id,
        name: args.name,
        displayName: args.displayName,
        lat: args.lat,
        lng: args.lng,
      });
      saveStore("wm_favorites_v1", rows);
      return { id: id };
    },
    deleteFavorite: async function (args) {
      var rows = store("wm_favorites_v1", []).filter(function (r) { return r.id !== args.id; });
      saveStore("wm_favorites_v1", rows);
      return { ok: true };
    },
    listTrips: async function () {
      var rows = store("wm_trips_v1", []);
      rows = rows.slice().sort(function (a, b) { return b.id - a.id; }).slice(0, 20);
      return {
        trips: rows.map(function (r) {
          return {
            id: r.id,
            originName: r.originName,
            destName: r.destName,
            mode: r.mode,
            distanceM: r.distanceM,
            durationS: r.durationS,
            createdAt: r.createdAt,
          };
        }),
      };
    },
    addTrip: async function (args) {
      var rows = store("wm_trips_v1", []);
      var id = nextId();
      rows.push({
        id: id,
        originName: args.originName,
        destName: args.destName,
        mode: args.mode,
        distanceM: args.distanceM,
        durationS: args.durationS,
        createdAt: new Date().toISOString(),
      });
      saveStore("wm_trips_v1", rows);
      return { id: id };
    },
    clearTrips: async function () {
      saveStore("wm_trips_v1", []);
      return { ok: true };
    },
  };

  function isActionsPost(input, init) {
    try {
      var method = "GET";
      var urlStr = "";
      if (typeof input === "string") {
        urlStr = input;
        if (init && init.method) method = String(init.method).toUpperCase();
      } else if (input && typeof input === "object") {
        urlStr = input.url || "";
        method = String(input.method || (init && init.method) || "GET").toUpperCase();
      }
      if (method !== "POST") return null;
      var u = new URL(urlStr, location.href);
      if (!u.pathname.endsWith("/actions")) return null;
      return u;
    } catch (e) {
      return null;
    }
  }

  function jsonResponse(obj, status) {
    return new Response(JSON.stringify(obj), {
      status: status,
      headers: { "Content-Type": "application/json" },
    });
  }

  var nativeFetch = window.fetch.bind(window);
  window.fetch = function (input, init) {
    var matched = isActionsPost(input, init);
    if (!matched) return nativeFetch(input, init);
    var bodyText = "";
    try {
      if (typeof input === "string") bodyText = init && init.body ? String(init.body) : "";
      else if (input && typeof input === "object") {
        if (init && init.body) bodyText = String(init.body);
        else if (typeof input.text === "function") {
          return input.text().then(function (t) { return dispatch(t); });
        }
      }
    } catch (e) { /* fall through */ }
    return dispatch(bodyText);

    function dispatch(text) {
      var payload = {};
      try { payload = JSON.parse(text || "{}"); } catch (e) { payload = {}; }
      var name = payload.action;
      var args = payload.args || {};
      var handler = handlers[name];
      if (!handler) {
        return Promise.resolve(jsonResponse({ error: "未知操作：" + String(name) }, 400));
      }
      return Promise.resolve()
        .then(function () { return handler(args); })
        .then(function (data) { return jsonResponse({ data: data }, 200); })
        .catch(function (err) {
          var msg = err && err.message ? String(err.message) : "操作失败，请重试";
          if (msg.length > 400) msg = msg.slice(0, 400);
          return jsonResponse({ error: msg }, 400);
        });
    }
  };
})();
