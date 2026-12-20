/* The FAQ page. Renders data/faq.js (written by tools/build_faq.py from your own copy of
   the game) as a classic text FAQ, and every area's map with its people, buildings,
   secrets, triggers and traps marked on it. */
(function () {
  "use strict";

  const W = 79;                         // columns of the text, as in the FAQs of old
  const D = window.FAQ_DATA;
  const main = document.getElementById("faq");
  document.getElementById("loading").remove();
  if (!D) {
    document.getElementById("missing").hidden = false;
    return;
  }

  // ---- small helpers ----------------------------------------------------------------
  function h(tag, props, ...kids) {
    const e = document.createElement(tag);
    for (const [k, v] of Object.entries(props || {})) {
      if (v == null || v === false) continue;
      if (k === "class") e.className = v;
      else if (k === "text") e.textContent = v;
      else if (k.startsWith("on")) e.addEventListener(k.slice(2), v);
      else e.setAttribute(k, v === true ? "" : v);
    }
    for (const k of kids.flat(Infinity)) {
      if (k == null || k === false) continue;
      e.append(k.nodeType ? k : String(k));
    }
    return e;
  }
  const NS = "http://www.w3.org/2000/svg";
  function s(tag, attrs) {
    const e = document.createElementNS(NS, tag);
    for (const [k, v] of Object.entries(attrs || {})) e.setAttribute(k, v);
    return e;
  }
  const rule = (c) => h("div", { class: "rule", "aria-hidden": "true", text: c.repeat(W) });
  const pad = (a, b, fill = ".") => {
    const n = W - a.length - b.length - 2;
    return a + " " + (n > 0 ? fill.repeat(n) : "") + " " + b;
  };
  const cap = (t) => t.charAt(0).toUpperCase() + t.slice(1);
  const hours = (hs) => hs ? hs.map((x) => String(x % 24).padStart(2, "0") + ":00").join("-") : "";
  const NPC = new Map(D.npcs.map((n) => [n.id, n]));
  const MAPS = new Map(D.maps.map((m) => [m.stem, m]));
  const QUEST = new Map(D.quests.map((q) => [q.bit, q]));
  const mapLink = (stem, label) => MAPS.has(stem)
    ? h("a", { href: "#map-" + stem, onclick: (ev) => { ev.preventDefault(); goTo(stem); } },
      label || `${MAPS.get(stem).title} [${stem.toUpperCase()}]`)
    : (label || stem.toUpperCase());
  const entryLink = (stem, id, label) => h("a", {
    href: `#${stem}-${id}`, onclick: (ev) => { ev.preventDefault(); goTo(stem, id); },
  }, label || id);

  // ---- what goes where ----------------------------------------------------------------
  const LAYERS = [
    { key: "people", label: "People", color: "#22a35a", shape: "circle", on: true },
    { key: "building", label: "Shops and services", color: "#3a7be0", shape: "square", on: true },
    { key: "secret", label: "Secrets and triggers", color: "#a052c9", shape: "diamond", on: true },
    { key: "trap", label: "Traps", color: "#e0393e", shape: "triangle", on: true },
    { key: "chest", label: "Chests", color: "#d79a12", shape: "square", on: true },
    { key: "exit", label: "Ways in and out", color: "#16a7b5", shape: "diamond", on: true },
    { key: "door", label: "Doors", color: "#8f8f8f", shape: "square", on: false },
    { key: "creature", label: "Creatures", color: "#f0782a", shape: "circle", on: false },
    { key: "spawn", label: "Spawn points", color: "#c9a04a", shape: "circle", on: false },
    { key: "item", label: "Items lying about", color: "#b07a42", shape: "circle", on: false },
  ];
  const LAYER = Object.fromEntries(LAYERS.map((l) => [l.key, l]));
  const joins = /joins the party|speaks to the party/;
  function layerOf(e) {
    switch (e.cat) {
      case "building": return e.people.length || e.later.length ? "people" : "building";
      case "secret": return e.outcomes.some((o) => o.does.some((t) => joins.test(t))) ? "people" : "secret";
      case "trap": return "trap";
      case "chest": return "chest";
      case "exit": case "arrival": return "exit";
      case "door": return "door";
      case "creature": return "creature";
      case "spawn": return "spawn";
      case "item": return "item";
    }
    return "secret";
  }
  const KIND = {
    "Dungeon Ent": "dungeon entrance", "Temple Ent": "temple entrance", "Merc Guild": "Mercenary Guild",
    "Element Guild": "Guild of the Elements", "Self Guild": "Guild of the Self", Throne: "Throne Room",
  };
  const isHome = (e) => /^(house|hosue)/i.test(e.kind || "");
  function buildingName(e) {
    if (isHome(e) && /^house$/i.test(e.name)) {
      const who = [...e.people, ...e.later].map((i) => NPC.get(i)).filter(Boolean);
      return who.length ? `Home of ${who[0].name}` : "A house";
    }
    return e.name;
  }
  function entryName(e) {
    if (e.cat === "building") return buildingName(e);
    if (e.cat === "secret" || e.cat === "trap") return e.name || "(no name shown)";
    return e.name;
  }

  // ---- the document --------------------------------------------------------------------
  const GROUPS = [
    { n: 2, key: "out", title: "TOWNS AND THE OUTDOORS", test: (m) => m.stem.startsWith("out") },
    { n: 3, key: "dun", title: "DUNGEONS", test: (m) => /^d\d\d$/.test(m.stem) },
    { n: 4, key: "tem", title: "TEMPLES", test: (m) => /^t\d$/.test(m.stem) },
    { n: 5, key: "cas", title: "CASTLES", test: (m) => /^cd\d$/.test(m.stem) },
    { n: 6, key: "spe", title: "SPECIAL PLACES", test: () => true },
  ];
  const placed = new Set();
  for (const g of GROUPS) {
    g.maps = D.maps.filter((m) => !placed.has(m.stem) && g.test(m));
    g.maps.forEach((m) => placed.add(m.stem));
    if (g.key === "out") {     // the map where a new game starts comes first
      g.maps.sort((a, b) => (hasStart(b) - hasStart(a)) || (a.stats?.number || 0) - (b.stats?.number || 0));
    }
    g.maps.forEach((m, i) => { m.num = `${g.n}.${String(i + 1).padStart(2, "0")}`; });
  }
  function hasStart(m) { return m.entries.some((e) => e.newgame) ? 1 : 0; }

  // who leads where: exits of every map, boats and coaches
  const ways = new Map(D.maps.map((m) => [m.stem, []]));
  for (const m of D.maps) {
    for (const e of m.entries) {
      if (e.cat === "exit" && ways.has(e.target)) ways.get(e.target).push({ from: m.stem, id: e.id, how: e.via_event || "" });
      if (e.cat === "building") {
        for (const r of e.routes || []) {
          if (ways.has(r.map)) ways.get(r.map).push({ from: m.stem, id: e.id, boat: e.kind === "Boats" ? "boat" : "coach", name: e.name });
        }
      }
    }
  }


  function banner() {
    const line = (t = "") => "|" + ("  " + t).padEnd(W - 2) + "|";
    const art = [
      " " + "_".repeat(W - 2),
      line(),
      line("M I G H T   A N D   M A G I C   V I"),
      line("The Mandate of Heaven"),
      line(),
      line("MAPS, PEOPLE, SECRETS AND TRAPS  -  an interactive FAQ"),
      line(),
      line(`Every area of the game, with everyone in it and every trigger, trap`),
      line(`and secret its scripts hold, explained from the game's own files.`),
      "|" + "_".repeat(W - 2) + "|",
      "",
      pad(" Version 1.0", `built ${D.built} `, " "),
    ].join("\n");
    return h("pre", { class: "t banner", text: art });
  }

  function contents() {
    const sec = h("section", { id: "toc" }, rule("="), h("h2", { text: pad(" TABLE OF CONTENTS", "[TOC] ", " ") }), rule("="));
    const box = h("div", { class: "t toc" });
    const row = (num, title, code, href) => {
      const a = `  ${num}  ${title}`;
      const b = `[${code}]`;
      const dots = Math.max(2, W - a.length - b.length - 2);
      box.append(h("div", { class: "line" },
        h("a", { href, onclick: (ev) => { ev.preventDefault(); document.querySelector(href)?.scrollIntoView(); } }, a),
        " " + ".".repeat(dots) + " ", h("span", { class: "dim", text: b })));
    };
    row("1.", "How to read this FAQ", "INTRO", "#intro");
    for (const g of GROUPS) {
      if (!g.maps.length) continue;
      row(`${g.n}.`, cap(g.title.toLowerCase()), g.key.toUpperCase(), "#part-" + g.key);
      for (const m of g.maps) row(` ${m.num}`, m.title, m.code, "#map-" + m.stem);
    }
    row("7.", "People: everyone, where to find them", "PEOPLE", "#people");
    row("8.", "Quests: who gives them, who ends them", "QUESTS", "#quests");
    row("9.", "Unused maps, and about this FAQ", "ABOUT", "#about");
    sec.append(box, h("p", { class: "para dim",
      text: "Tip: every section has a search code in [BRACKETS]. Press Ctrl+F (Cmd+F) and type the code to jump there, the way FAQs always worked. Or use the search box below." }));
    return sec;
  }

  function searchBox() {
    const results = h("div", { class: "results t", role: "list" });
    const input = h("input", { type: "search", placeholder: "a name, a place, a quest ...", "aria-label": "Search the FAQ" });
    const index = [];
    for (const n of D.npcs) if (n.places.length) index.push({ text: n.name + (n.job ? ` (${n.job})` : ""), go: () => goTo(n.places[0].map, n.places[0].entry), where: placeText(n.places[0]) });
    for (const m of D.maps) {
      index.push({ text: `${m.title} [${m.code}]`, go: () => goTo(m.stem), where: "map" });
      for (const e of m.entries) {
        if (["building", "secret", "trap", "chest"].includes(e.cat) && entryName(e)) {
          index.push({ text: `${entryName(e)}`, go: () => goTo(m.stem, e.id), where: `${m.code} ${e.id}` });
        }
        if (e.cat === "chest") for (const it of e.items) if (!it.startsWith("random")) index.push({ text: it, go: () => goTo(m.stem, e.id), where: `in ${m.code} ${e.id}` });
      }
    }
    for (const q of D.quests) index.push({ text: q.text, go: () => document.getElementById("q-" + q.bit)?.scrollIntoView(), where: `quest ${q.bit}` });
    input.addEventListener("input", () => {
      const q = input.value.trim().toLowerCase();
      results.replaceChildren();
      if (q.length < 2) return;
      const hits = index.filter((x) => x.text.toLowerCase().includes(q)).slice(0, 40);
      for (const x of hits) {
        results.append(h("div", { class: "line", role: "listitem" }, "  - ",
          h("a", { href: "#", onclick: (ev) => { ev.preventDefault(); x.go(); } }, x.text), h("span", { class: "dim", text: `  ${x.where}` })));
      }
      if (!hits.length) results.append(h("div", { class: "line dim", text: "  nothing found" }));
    });
    return h("div", { class: "search" }, h("label", { class: "t" }, "Search: ", input), results);
  }

  function intro() {
    const p = (t) => h("p", { class: "para", text: t });
    const legend = h("div", { class: "t" }, LAYERS.map((l) =>
      h("div", {}, "   ", swatch(l), ` ${l.label}`, h("span", { class: "dim", text: l.on ? "" : "   (off at first)" }))));
    return h("section", { id: "intro" },
      rule("="), h("h2", { text: pad(" 1. HOW TO READ THIS FAQ", "[INTRO] ", " ") }), rule("="),
      p("Each area of the game has a section of its own: where it is, how to get there, what lives there, then the map, then the lists of what the map shows. Every mark on a map has a code, B1, S4 and so on, and the same code starts its line in the lists under the map. Click a mark to read about it; click a code in the lists to find it on the map. Drag to move the map, use the wheel or + and - to zoom."),
      p("The codes:  B  buildings and the people in them,  S  secrets, triggers and traps,  C  chests,  E  ways out,  A  where you arrive,  D  doors,  M  creatures,  N  spawn points,  I  items lying about. The marks have these colors, and the boxes over each map turn them on and off:"),
      legend,
      p("Outdoors the map is the game's own map of the area, north up. Indoors it is the lines the game draws on its own map, and the floors, colored by height: dark blue is low, sand is high. Where a dungeon has floors above each other, the level buttons pick one."),
      p("How a trigger is set off: you click it, you walk onto it (a pressure plate, often invisible), it fires when you enter the map, or it runs on a timer. What it does is told for every way through its script, with the conditions that lead there: \"the first time\", \"while uses are left\", \"with the quest ...\". A trigger that remembers being used does so until the map resets (see Resets in each area's header). Under every entry, [+] script shows the game's script itself, step by step."),
      p("Doors are numbered as in the map file. A switch that opens doors somewhere else draws a line to them when you click it; so do teleporters (to where they lead), ambushes (to where the creatures appear) and traps (to where the spell comes from)."),
      p("Base stats are permanent; a bonus lasts until you rest. \"The active character\" is the one who clicked."));
  }

  function swatch(l) {
    return h("span", { class: "sw", style: `background:${l.color}`, "aria-hidden": "true" });
  }

  function placeText(pl) {
    const m = MAPS.get(pl.map);
    return `${m ? m.code : pl.map} ${pl.entry}` + (pl.house ? ` (${pl.house})` : "");
  }

  // ---- one area ------------------------------------------------------------------------
  function mapSection(m) {
    const sec = h("section", { id: "map-" + m.stem, "data-stem": m.stem });
    sec.append(rule("="), h("h2", { text: pad(` ${m.num}  ${m.title.toUpperCase()}`, `[${m.code}] `, " ") }), rule("="));
    const info = h("div", { class: "t" });
    const field = (name, ...value) => info.append(h("div", { class: "field" }, ` ${(name + " ").padEnd(13, name ? "." : " ")} `, ...value));
    const outdoors = m.kind === "outdoor";
    field("Map file", `${m.file} (${outdoors ? "outdoors, square " + m.stem.slice(3).toUpperCase() : "indoors"})`);
    if (Object.keys(m.neighbors).length) {
      const parts = [];
      for (const side of ["north", "east", "south", "west"]) {
        if (m.neighbors[side]) parts.push(side + ": ", mapLink(m.neighbors[side]), "  ");
      }
      field("Borders", ...parts, h("span", { class: "dim", text: "(walk off the edge of the map)" }));
    }
    const inn = ways.get(m.stem) || [];
    if (inn.length) {
      const seen = new Set();
      const parts = [];
      for (const w of inn) {
        const key = w.from + (w.boat || "");
        if (seen.has(key)) continue;
        seen.add(key);
        if (parts.length) parts.push("; ");
        parts.push(w.boat ? `${w.boat} from ` : "from ", mapLink(w.from), " (", entryLink(w.from, w.id), ")");
      }
      field("Way in", ...parts);
    }
    const slots = (m.slots || []).filter(Boolean);
    if (slots.length) {
      slots.forEach((sl, i) => field(i ? "" : "Creatures", `${sl.names.join(" / ")}`, h("span", { class: "dim", text: `  (groups of ${sl.count})` })));
    }
    if (m.stats) {
      const bits = [];
      if (+m.stats.reset) bits.push(`resets every ${m.stats.reset} days`);
      if (+m.stats.trap) bits.push(`trap level ${m.stats.trap}`);
      if (+m.stats.lock) bits.push(`lock level ${m.stats.lock}`);
      if (+m.stats.treasure) bits.push(`treasure level ${m.stats.treasure}`);
      if (bits.length) field("Resets", bits.join(", "));
    }
    const count = (c) => m.entries.filter((e) => c.includes(e.cat)).length;
    const short = [[count(["building"]), "building"], [count(["secret", "trap"]), "secret, trigger and trap", "secrets, triggers and traps"],
      [count(["chest"]), "chest"]].filter(([n]) => n).map(([n, one, many]) => `${n} ${n === 1 ? one : many || one + "s"}`);
    if (short.length) field("In short", short.join(", "));
    sec.append(info);

    const view = new MapView(m);
    sec.append(view.root);
    m.view = view;

    const lists = [
      ["BUILDINGS AND THE PEOPLE IN THEM", ["building"]],
      ["SECRETS, TRIGGERS AND TRAPS", ["secret", "trap"]],
      ["CHESTS", ["chest"]],
      ["WAYS IN AND OUT", ["exit", "arrival"]],
      ["DOORS", ["door"]],
      ["CREATURES", ["creature", "spawn"]],
      ["ITEMS LYING ABOUT", ["item"]],
    ];
    for (const [title, cats] of lists) {
      const es = m.entries.filter((e) => cats.includes(e.cat));
      if (!es.length) continue;
      if (title.startsWith("SECRETS")) es.sort((a, b) => +a.id.slice(1) - +b.id.slice(1));
      sec.append(rule("-"), h("h3", { text: ` ${title}` }), rule("-"));
      const list = h("div", { class: "list t" });
      for (const e of es) list.append(entryBlock(m, e, false));
      sec.append(list);
    }
    return sec;
  }

  function entryBlock(m, e, inCard) {
    const color = LAYER[layerOf(e)].color;
    const div = h("div", { class: "entry", id: inCard ? null : `${m.stem}-${e.id}`, "data-id": e.id });
    const id = h("span", {
      class: "id", style: `color:${color}`, title: "show on the map", text: e.id,
      onclick: () => { if (!inCard) goTo(m.stem, e.id); },
    });
    div.append(id, h("b", { text: entryName(e) }));
    const tags = (e.tags || []).filter((t) => !["other"].includes(t));
    if (tags.length) div.append("  ", h("span", { class: "tag dim", text: tags.map((t) => `[${t.toUpperCase()}]`).join(" ") }));
    const sub = (...k) => div.append(h("span", { class: "sub" }, ...k));
    const places = e.spots.length;
    switch (e.cat) {
      case "building": {
        const kind = KIND[e.kind] || (isHome(e) ? "home" : e.kind);
        const bits = [kind];
        if (e.keeper && !isHome(e)) bits.push(`kept by ${e.keeper}${e.title ? ", " + e.title : ""}`);
        if (e.hours && !isHome(e)) bits.push(`open ${hours(e.hours)}`);
        if (!isHome(e)) sub(h("span", { class: "dim", text: bits.filter(Boolean).join(" · ") }));
        for (const r of e.routes || []) {
          sub("  to ", mapLink(r.map, `${r.to} [${r.map.toUpperCase()}]`), ` on ${r.days.join(", ")}`, r.travel ? `, ${r.travel} days` : "");
        }
        for (const i of e.people) sub(person(NPC.get(i), m));
        for (const i of e.later) sub(person(NPC.get(i), m, true));
        if (!places && !inCard) sub(h("span", { class: "dim", text: "(not found on the map: entered through a script)" }));
        break;
      }
      case "secret": case "trap": {
        const how = (e.how || []).join("; ");
        sub(h("span", { class: "dim", text: (how ? cap(how) : "Not set off by anything on this map") + (places > 1 ? ` · ${places} places` : "") }));
        for (const o of e.outcomes) div.append(h("span", { class: "way" }, "- " + outcomeText(o)));
        if (!inCard && e.script?.length) {
          div.append(h("details", {}, h("summary", { text: `script (event ${e.event})` }), h("pre", { text: e.script.join("\n") })));
        }
        break;
      }
      case "chest": {
        const bits = [e.kind || "chest"];
        if (e.via?.length) bits.push("opened by " + e.via.join(", "));
        if (e.hidden) bits.push("nothing on the map opens it");
        sub(h("span", { class: "dim", text: bits.join(" · ") }));
        const counted = new Map();
        for (const it of e.items) counted.set(it, (counted.get(it) || 0) + 1);
        const items = [...counted].map(([it, n]) => (n > 1 ? `${n} x ` : "") + (it.startsWith("random") ? it : `"${it}"`));
        sub(items.length ? "Holds: " + items.join(", ") : h("span", { class: "dim", text: "Empty, or filled by the game when it is opened" }));
        break;
      }
      case "exit":
        sub("to ", mapLink(e.target), e.via ? h("span", { class: "dim", text: `  (the door reads "${e.via}")` }) : "",
          e.via_event ? h("span", { class: "dim" }, "  through ", entryLink(m.stem, e.via_event)) : "");
        break;
      case "arrival":
        if (e.source) sub("from ", mapLink(e.source));
        else sub(h("span", { class: "dim", text: e.newgame ? "where a new game begins" : "the map's \"Party Start\" mark" }));
        break;
      case "door":
        sub(h("span", { class: "dim", text: "Click to open. Doors that need a key or a switch are among the secrets and triggers above." }));
        break;
      case "creature":
        sub(h("span", { class: "dim", text: e.peasant ? "Townsfolk, each with a name and a trade of their own when you talk to them" : `placed on the map at the start${places > 1 ? `, ${places} of them` : ""}` }));
        break;
      case "spawn":
        sub(h("span", { class: "dim", text: `${places} spawn point${places > 1 ? "s" : ""}` + (e.tier == null ? `, a group of ${e.count} of any strength each` : ", one each") }));
        break;
      case "item":
        if (places > 1) sub(h("span", { class: "dim", text: `${places} of them` }));
        break;
    }
    return div;
  }

  const NO_IF = /^(the first|every|once|until|while|after|before|with|without|on |in |not |by chance|if |when |any other|you answer|depending|the second|the third)/;
  function outcomeText(o) {
    const when = o.when === "use" ? "" : o.when === "load" ? "On entering the map" : cap(o.when.replace(/^timer:/, ""));
    let conds = "";
    if (o.conds.length) {
      const c = o.conds.join(", and ");
      conds = NO_IF.test(o.conds[0]) ? c : "if " + c;
    }
    const head = [when, conds].filter(Boolean).join(", ");
    const does = o.does.join("; ");
    return head ? `${cap(head)}: ${does}.` : `${cap(does)}.`;
  }

  function person(n, m, later) {
    if (!n) return "";
    const parts = [];
    const face = h("img", { class: "facepic", src: `data/faces/npc${String(n.pic).padStart(3, "0")}.png`, alt: "", loading: "lazy", onerror: (ev) => ev.target.remove() });
    parts.push(face, h("a", { href: "#npc-" + n.id, title: "in the people index" }, h("b", { text: n.name })));
    if (n.job) parts.push(`, ${n.job}`);
    if (later) {
      const mv = n.moves.find((x) => x.map === m.stem);
      parts.push(h("span", { class: "dim", text: " (moves here later" + (mv?.by.startsWith("dialogue") ? ", after a talk" : "") + ")" }));
    }
    const qs = [];
    for (const b of n.gives) qs.push(["gives", b]);
    for (const b of n.ends) qs.push(["ends", b]);
    if (n.topics.length) parts.push(h("span", { class: "dim", text: `  talks about: ${n.topics.join(", ")}` }));
    for (const [verb, b] of qs) {
      const q = QUEST.get(b);
      parts.push(h("span", { class: "sub" }, `   ${verb} quest `, h("a", { href: "#q-" + b }, q ? `"${q.text}"` : `#${b}`)));
    }
    return h("span", { class: "person" }, "* ", ...parts);
  }

  // ---- people and quests ----------------------------------------------------------------
  function peopleIndex() {
    const sec = h("section", { id: "people" }, rule("="), h("h2", { text: pad(" 7. PEOPLE: EVERYONE, WHERE TO FIND THEM", "[PEOPLE] ", " ") }), rule("="));
    const list = h("div", { class: "list t" });
    let letter = "";
    const found = D.npcs.filter((n) => n.places.length);
    for (const n of found) {
      const L = n.name.charAt(0).toUpperCase();
      if (L !== letter) {
        letter = L;
        list.append(h("div", { class: "dim", text: `\n -- ${L} ` + "-".repeat(W - 6) }));
      }
      const where = [];
      for (const pl of n.places) {
        if (where.length) where.push("; ");
        const what = pl.joins ? "joins you" : pl.speaks ? "speaks" : pl.later ? "later" : "";
        where.push(entryLink(pl.map, pl.entry, `${MAPS.get(pl.map)?.code || pl.map} ${pl.entry}`),
          pl.house ? ` ${pl.house}` : "", what ? ` (${what})` : "");
      }
      const div = h("div", { class: "entry", id: "npc-" + n.id }, h("b", { text: n.name }), n.job ? `, ${n.job}` : "",
        h("span", { class: "sub" }, "  ", ...where));
      for (const b of n.gives) { const q = QUEST.get(b); if (q) div.append(h("span", { class: "sub dim" }, "  gives ", h("a", { href: "#q-" + b }, `"${q.text}"`))); }
      for (const b of n.ends) { const q = QUEST.get(b); if (q) div.append(h("span", { class: "sub dim" }, "  ends ", h("a", { href: "#q-" + b }, `"${q.text}"`))); }
      list.append(div);
    }
    sec.append(h("p", { class: "para", text: `${found.length} people with a name and a place. Click the code to see where they are. Peasants in the streets get a random name and trade from the game when you meet them, so they are not here.` }), list);
    const lost = D.npcs.filter((n) => !n.places.length && n.name);
    if (lost.length) {
      sec.append(h("p", { class: "para dim", text: `Not placed by any map or building (left over in the game's table, or met only through a story event): ${lost.map((n) => n.name).join(", ")}.` }));
    }
    return sec;
  }

  function questIndex() {
    const sec = h("section", { id: "quests" }, rule("="), h("h2", { text: pad(" 8. QUESTS: WHO GIVES THEM, WHO ENDS THEM", "[QUESTS] ", " ") }), rule("="));
    const list = h("div", { class: "list t" });
    for (const q of D.quests) {
      const div = h("div", { class: "entry", id: "q-" + q.bit }, h("span", { class: "id dim", text: `Q${q.bit}` }), h("b", { text: q.text }));
      const who = (ids) => ids.map((i) => NPC.get(i)).filter(Boolean).flatMap((n, k) => [k ? ", " : "", h("a", { href: "#npc-" + n.id }, n.name)]);
      if (q.start) div.append(h("span", { class: "sub" }, "the party has it from the start of a new game"));
      if (q.givers.length) div.append(h("span", { class: "sub" }, "given by ", ...who(q.givers)));
      if (q.takers.length) div.append(h("span", { class: "sub" }, "ended by ", ...who(q.takers)));
      if (q.events.length) {
        div.append(h("span", { class: "sub" }, "on the maps: ", ...q.events.flatMap(([stem, id], k) => [k ? ", " : "", entryLink(stem, id, `${MAPS.get(stem)?.code} ${id}`)])));
      }
      list.append(div);
    }
    sec.append(h("p", { class: "para", text: "The quests of the game's quest log, with the people whose talk starts and ends them, and the places on the maps whose scripts check or change them." }), list);
    return sec;
  }

  function about() {
    return h("section", { id: "about" },
      rule("="), h("h2", { text: pad(" 9. UNUSED MAPS, AND ABOUT THIS FAQ", "[ABOUT] ", " ") }), rule("="),
      h("p", { class: "para", text: `The game's files also hold ${D.unused.length} maps that are named "pending" in its own table and that nothing leads to: ${D.unused.map((u) => u.stem).join(", ")}. They are left out.` }),
      h("p", { class: "para", text: "This FAQ is made by tools/build_faq.py of mm6-redux from your own copy of the game (make faq). It holds the game's names, texts and maps, so it is not in the repository: it stays on your computer, in docs/faq/data." }),
      h("p", { class: "para", text: "The explanations are worked out from the scripts: every way through an event, with what it tests and what it changes. Where the game's code decides something the scripts do not show (which surfaces count as clicked, what a timer does between visits), the FAQ says what the script says and no more." }),
      h("p", { class: "para dim", text: "VERSION HISTORY\n  1.0   first version: all areas, people, quests, secrets, triggers and traps." }),
      h("pre", { class: "t dim", text: "\n" + "=".repeat(W) + "\n" + "END OF FILE".padStart(45) + "\n" + "=".repeat(W) }));
  }

  // ---- going to a place ---------------------------------------------------------------
  function goTo(stem, id) {
    const m = MAPS.get(stem);
    if (!m) return;
    const sec = document.getElementById("map-" + stem);
    if (!id) { sec.scrollIntoView(); return; }
    m.view.ensure();
    m.view.select(id, true);
    m.view.root.scrollIntoView({ block: "center" });
  }

  // ---- the map --------------------------------------------------------------------------
  const geometryWaiting = new Map();
  window.FAQ = {
    geometry(stem, g) {
      const done = geometryWaiting.get(stem);
      if (done) done(g);
    },
  };
  function loadGeometry(stem, file) {
    return new Promise((resolve, reject) => {
      geometryWaiting.set(stem, resolve);
      const tag = document.createElement("script");
      tag.src = "data/" + file;
      tag.onerror = reject;
      document.head.append(tag);
    });
  }

  const HEIGHTS = ["#253e6b", "#2b5f78", "#2f7a6d", "#5b8a4f", "#93884a", "#b9874e"];
  const shapes = {
    circle: () => s("circle", { r: 6 }),
    square: () => s("rect", { x: -5.5, y: -5.5, width: 11, height: 11, rx: 1.5 }),
    diamond: () => s("path", { d: "M0,-7.5 L7.5,0 L0,7.5 L-7.5,0 Z" }),
    triangle: () => s("path", { d: "M0,-7.5 L7.5,6 L-7.5,6 Z" }),
  };
  const observer = new IntersectionObserver((items) => {
    for (const it of items) if (it.isIntersecting) it.target.__view?.ensure();
  }, { rootMargin: "600px 0px" });

  class MapView {
    constructor(m) {
      this.m = m;
      this.built = false;
      this.on = Object.fromEntries(LAYERS.map((l) => [l.key, l.on]));
      this.level = null;
      this.root = h("div", { class: "mapwrap" });
      const present = new Set(m.entries.map(layerOf));
      this.layerBox = h("div", { class: "layers" });
      for (const l of LAYERS) {
        if (!present.has(l.key)) continue;
        const input = h("input", { type: "checkbox" });
        input.checked = l.on;
        input.addEventListener("change", () => { this.on[l.key] = input.checked; this.refresh(); });
        this.layerBox.append(h("label", {}, input, h("span", { class: "box" }), swatch(l), l.label));
      }
      this.levelBox = h("div", { class: "levels", hidden: true });
      this.frame = h("div", { class: "frame" });
      this.card = h("div", { class: "card", hidden: true });
      this.root.append(this.layerBox, this.levelBox, this.frame);
      this.root.__view = this;
      observer.observe(this.root);
    }

    ensure() {
      if (this.built) return;
      this.built = true;
      const m = this.m;
      const [x0, y0, x1, y1] = m.bounds;
      const margin = Math.max(x1 - x0, y1 - y0) * 0.03;
      this.full = { x: x0 - margin, y: -y1 - margin, w: x1 - x0 + 2 * margin, h: y1 - y0 + 2 * margin };
      // as tall as the map's shape asks, within reason
      const width = this.frame.getBoundingClientRect().width || 1000;
      this.frame.style.height = Math.round(Math.max(340, Math.min(window.innerHeight * 0.78, width * this.full.h / this.full.w))) + "px";
      this.svg = s("svg", { role: "img", "aria-label": `Map of ${m.title}` });
      this.bg = s("g");
      this.links = s("g");
      this.marks = s("g");
      this.svg.append(this.bg, this.links, this.marks);
      this.frame.append(this.svg, this.card,
        h("div", { class: "zoom" },
          h("button", { type: "button", title: "zoom in", text: "+", onclick: () => this.zoom(1 / 1.6) }),
          h("button", { type: "button", title: "zoom out", text: "-", onclick: () => this.zoom(1.6) }),
          h("button", { type: "button", title: "the whole map", text: "fit", onclick: () => this.fit() })),
        h("div", { class: "note", text: m.kind === "outdoor" ? "north is up" : "the game's own map lines; north is up" }));
      if (m.image) {
        const img = s("image", { href: "data/" + m.image, x: -32768, y: -32768, width: 65536, height: 65536, preserveAspectRatio: "none" });
        this.bg.append(img);
        this.img = img;
      } else if (m.geometry) {
        this.frame.querySelector(".note").textContent = "loading the map ...";
        loadGeometry(m.stem, m.geometry).then((g) => {
          this.drawGeometry(g);
          this.frame.querySelector(".note").textContent = "the game's own map lines, floors by height; north is up";
        }, () => { this.frame.querySelector(".note").textContent = "the map lines are missing: run make faq"; });
      }
      this.drawMarks();
      this.fit();
      this.refresh();
      this.interact();
    }

    drawGeometry(g) {
      const zs = g.floors.map((f) => f[0]);
      const lo = Math.min(...zs, 0), hi = Math.max(...zs, 0);
      const span = hi - lo;
      const n = span < 500 ? 1 : Math.min(HEIGHTS.length, Math.ceil(span / 700));
      this.band = (z) => n === 1 ? 0 : Math.max(0, Math.min(n - 1, Math.floor((z - lo) / (span / n + 1e-9))));
      this.bands = n;
      const floors = Array.from({ length: n }, () => []);
      for (const f of g.floors) {
        const pts = [];
        for (let i = 1; i < f.length; i += 2) pts.push(`${f[i]},${-f[i + 1]}`);
        floors[this.band(f[0])].push("M" + pts.join("L") + "Z");
      }
      const lines = Array.from({ length: n }, () => []);
      for (const [ax, ay, bx, by, z] of g.lines) lines[this.band(z)].push(`M${ax},${-ay}L${bx},${-by}`);
      this.geo = [];
      for (let b = 0; b < n; b++) {
        const color = n === 1 ? HEIGHTS[1] : HEIGHTS[Math.round(b * (HEIGHTS.length - 1) / Math.max(1, n - 1))];
        const grp = s("g", { "data-band": b });
        grp.append(s("path", { class: "geo-floor", d: floors[b].join(""), fill: color, "fill-opacity": 0.55 }),
          s("path", { class: "geo-line", d: lines[b].join(""), stroke: lighten(color) }));
        this.bg.append(grp);
        this.geo.push(grp);
      }
      if (n > 1) {
        this.levelBox.hidden = false;
        const buttons = [];
        const pick = (b) => {
          this.level = b;
          buttons.forEach((x, i) => x.setAttribute("aria-pressed", String(i === (b == null ? 0 : b + 1))));
          this.refresh();
        };
        buttons.push(h("button", { type: "button", "aria-pressed": "true", text: "all", onclick: () => pick(null) }));
        for (let b = 0; b < n; b++) buttons.push(h("button", { type: "button", "aria-pressed": "false", text: String(b + 1), onclick: () => pick(b) }));
        this.levelBox.append("Height: ", ...buttons.flatMap((x) => [x, " "]), h("span", { class: "dim", text: " (1 is lowest)" }));
      }
      this.refresh();
    }

    drawMarks() {
      this.marks.replaceChildren();
      this.markers = [];
      for (const e of this.m.entries) {
        const layer = LAYER[layerOf(e)];
        e.spots.forEach((p, k) => {
          const g = s("g", { class: "mk", "data-id": e.id });
          const shape = shapes[layer.shape]();
          shape.setAttribute("class", "shape");
          shape.setAttribute("fill", layer.color);
          if (layer.key === "spawn" || layer.key === "item") shape.setAttribute("transform", "scale(0.7)");
          const title = s("title");
          title.textContent = `${e.id}  ${entryName(e)}`;
          const label = s("text", { x: 9, y: 4 });
          label.textContent = e.id;
          g.append(shape, label, title);
          g.addEventListener("click", (ev) => { ev.stopPropagation(); this.select(e.id); });
          this.marks.append(g);
          this.markers.push({ g, e, p, k, layer: layer.key });
        });
      }
      // labels are shown once the marks are far enough apart on screen
      const ps = this.markers.filter((x) => this.on[x.layer]).map((x) => x.p);
      const near = [];
      for (let i = 0; i < ps.length; i++) {
        let best = Infinity;
        for (let j = 0; j < ps.length; j++) {
          if (i === j) continue;
          const d = Math.hypot(ps[i][0] - ps[j][0], ps[i][1] - ps[j][1]);
          if (d < best) best = d;
        }
        if (best < Infinity) near.push(best);
      }
      near.sort((a, b) => a - b);
      this.spacing = near.length ? near[Math.floor(near.length * 0.3)] : Infinity;
    }

    refresh() {
      for (const x of this.markers || []) {
        const shown = this.on[x.layer];
        x.g.style.display = shown ? "" : "none";
        const faded = this.level != null && this.band && this.band(x.p[2]) !== this.level;
        x.g.classList.toggle("faded", !!faded);
      }
      (this.geo || []).forEach((g, b) => g.classList.toggle("dimmed", this.level != null && b !== this.level));
      this.place();
    }

    // the view: what part of the map shows, in map units (y down)
    set(v) {
      const r = this.frame.getBoundingClientRect();
      const aspect = r.width / Math.max(1, r.height);
      if (v.w / v.h > aspect) { const nh = v.w / aspect; v = { ...v, y: v.y - (nh - v.h) / 2, h: nh }; }
      else { const nw = v.h * aspect; v = { ...v, x: v.x - (nw - v.w) / 2, w: nw }; }
      this.v = v;
      this.svg.setAttribute("viewBox", `${v.x} ${v.y} ${v.w} ${v.h}`);
      this.place();
    }
    fit() { this.set({ ...this.full }); }
    zoom(f, cx, cy) {
      const v = this.v;
      const maxw = this.full.w * 1.4;
      const minw = 600;
      const w = Math.max(minw, Math.min(maxw, v.w * f));
      const k = w / v.w;
      cx = cx ?? v.x + v.w / 2;
      cy = cy ?? v.y + v.h / 2;
      this.set({ x: cx - (cx - v.x) * k, y: cy - (cy - v.y) * k, w: v.w * k, h: v.h * k });
    }
    center(p, w) {
      const v = this.v;
      const nw = Math.min(v.w, w);
      const nh = v.h * nw / v.w;
      this.set({ x: p[0] - nw / 2, y: -p[1] - nh / 2, w: nw, h: nh });
    }
    place() {
      if (!this.v || !this.markers) return;
      const r = this.frame.getBoundingClientRect();
      const upp = this.v.w / Math.max(1, r.width);          // map units per screen pixel
      for (const x of this.markers) x.g.setAttribute("transform", `translate(${x.p[0]},${-x.p[1]}) scale(${upp})`);
      for (const t of this.links.querySelectorAll(".target")) t.setAttribute("transform", `translate(${t.dataset.x},${t.dataset.y}) scale(${upp})`);
      this.svg.classList.toggle("nolabels", this.spacing / upp < 26);
      // the game's picture of the map is small: close up, its pixels show square
      if (this.img) this.img.style.imageRendering = 128 / upp > 3 ? "pixelated" : "auto";
    }

    interact() {
      let drag = null;
      const toMap = (ev) => {
        const r = this.frame.getBoundingClientRect();
        return [this.v.x + (ev.clientX - r.left) / r.width * this.v.w, this.v.y + (ev.clientY - r.top) / r.height * this.v.h];
      };
      this.frame.addEventListener("pointerdown", (ev) => {
        if (ev.target.closest(".zoom, .card")) return;
        drag = { x: ev.clientX, y: ev.clientY, v: { ...this.v }, moved: false, id: ev.pointerId };
      });
      this.frame.addEventListener("pointermove", (ev) => {
        if (!drag || ev.pointerId !== drag.id) return;
        const r = this.frame.getBoundingClientRect();
        const dx = (ev.clientX - drag.x) / r.width * drag.v.w;
        const dy = (ev.clientY - drag.y) / r.height * drag.v.h;
        if (!drag.moved && Math.hypot(ev.clientX - drag.x, ev.clientY - drag.y) > 4) {
          drag.moved = true;
          this.frame.classList.add("drag");
          this.frame.setPointerCapture(ev.pointerId);
        }
        if (drag.moved) this.set({ ...drag.v, x: drag.v.x - dx, y: drag.v.y - dy });
      });
      const end = (ev) => {
        if (!drag) return;
        if (!drag.moved && !ev.target.closest(".mk, .zoom, .card")) this.select(null);
        this.frame.classList.remove("drag");
        drag = null;
      };
      this.frame.addEventListener("pointerup", end);
      this.frame.addEventListener("pointercancel", end);
      this.frame.addEventListener("wheel", (ev) => {
        ev.preventDefault();
        const [cx, cy] = toMap(ev);
        this.zoom(Math.exp(ev.deltaY * (ev.deltaMode ? 0.05 : 0.0018)), cx, cy);
      }, { passive: false });
      new ResizeObserver(() => this.v && this.set(this.v)).observe(this.frame);
    }

    select(id, center) {
      const m = this.m;
      document.querySelectorAll(`#map-${m.stem} .entry.sel`).forEach((x) => x.classList.remove("sel"));
      this.links.replaceChildren();
      for (const x of this.markers || []) x.g.classList.toggle("sel", x.e.id === id);
      if (!id) { this.card.hidden = true; return; }
      const e = m.entries.find((x) => x.id === id);
      if (!e) return;
      const layer = layerOf(e);
      if (!this.on[layer]) {
        this.on[layer] = true;
        const box = [...this.layerBox.querySelectorAll("label")].find((l) => l.textContent.endsWith(LAYER[layer].label));
        if (box) box.querySelector("input").checked = true;
        this.refresh();
      }
      document.getElementById(`${m.stem}-${id}`)?.classList.add("sel");
      // lines to what it sets off: doors, teleport spots, ambushes, the source of a spell
      for (const L of e.links || []) {
        for (const p of e.spots) {
          this.links.append(s("line", { class: "link", x1: p[0], y1: -p[1], x2: L.to[0], y2: -L.to[1] }));
        }
        const t = s("g", { class: "target", "data-x": L.to[0], "data-y": -L.to[1] });
        const shape = shapes[L.kind === "teleport" ? "diamond" : L.kind === "summon" || L.kind === "spell" ? "triangle" : "square"]();
        shape.setAttribute("class", "shape");
        shape.setAttribute("transform", "scale(0.7)");
        const title = s("title");
        title.textContent = L.label;
        t.append(shape, title);
        this.links.append(t);
      }
      this.card.replaceChildren(h("span", { class: "close", title: "close", text: "[x]", onclick: () => this.select(null) }),
        entryBlock(m, e, true),
        h("div", { class: "dim" }, h("a", { href: `#${m.stem}-${id}`, onclick: (ev) => { ev.preventDefault(); document.getElementById(`${m.stem}-${id}`)?.scrollIntoView({ block: "center" }); } }, "read it in the list")));
      this.card.hidden = false;
      this.place();
      if (center && e.spots.length) this.center(e.spots[0], m.kind === "outdoor" ? 16000 : 9000);
    }
  }

  function lighten(hex) {
    const n = parseInt(hex.slice(1), 16);
    const c = [n >> 16, (n >> 8) & 255, n & 255].map((v) => Math.round(v + (255 - v) * 0.55));
    return "#" + c.map((v) => v.toString(16).padStart(2, "0")).join("");
  }

  // ---- now that everything is declared, write the document ---------------------------
  const only = new URLSearchParams(location.search).get("map");
  if (only && MAPS.has(only)) {
    main.append(banner(), h("p", { class: "para" }, h("a", { href: location.pathname, text: "<< the whole FAQ" })), mapSection(MAPS.get(only)));
    const hit = decodeURIComponent(location.hash.slice(1)).match(/^(.+)-([A-Z]\d+)$/);
    if (hit && hit[1] === only) goTo(only, hit[2]);
    return;
  }
  main.append(banner(), contents(), searchBox(), intro());
  for (const g of GROUPS) {
    if (!g.maps.length) continue;
    main.append(h("section", { id: "part-" + g.key },
      rule("="), h("h2", { text: pad(` ${g.n}. ${g.title}`, `[${g.key.toUpperCase()}]`, " ") }), rule("=")));
    for (const m of g.maps) main.append(mapSection(m));
  }
  main.append(peopleIndex(), questIndex(), about());

  // a link to one entry, #d01-S2, opens its map there
  if (location.hash) {
    const name = decodeURIComponent(location.hash.slice(1));
    const hit = name.match(/^(.+)-([A-Z]\d+)$/);
    if (hit && MAPS.has(hit[1])) goTo(hit[1], hit[2]);
    else document.getElementById(name)?.scrollIntoView();
  }
})();
