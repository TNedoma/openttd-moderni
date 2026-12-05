class_name Icons
extends RefCounted
## Toolbar pictograms drawn as SVG and rasterised at high resolution.

static var _cache := {}
const W := "#f2f4f7"
const SVG := {
	"select": '<path d="M12 6 L12 38 L20 31 L26 43 L31 41 L25 29 L36 28 Z" fill="#f2f4f7" stroke="#1b2430" stroke-width="2" stroke-linejoin="round"/>',
	"road": '<path d="M14 44 L20 4 L28 4 L34 44 Z" fill="#59616d"/><path d="M24 7v6M24 18v7M24 31v9" stroke="#f2f4f7" stroke-width="2.6"/><path d="M14 44 L20 4M34 44 L28 4" stroke="#f2f4f7" stroke-width="2"/>',
	"rail": '<path d="M15 44 L20 4M33 44 L28 4" stroke="#f2f4f7" stroke-width="3"/><path d="M13 38h22M14.5 29h19M16 20.5h16M17.5 12h13" stroke="#c49a6c" stroke-width="3.4"/>',
	"stop": '<rect x="8" y="16" width="24" height="5" rx="2" fill="#3d8bfd"/><path d="M11 21v20M29 21v20" stroke="#f2f4f7" stroke-width="2.6"/><rect x="13" y="32" width="14" height="3" fill="#c49a6c"/><circle cx="39" cy="12" r="6" fill="#3d8bfd" stroke="#f2f4f7" stroke-width="2"/><path d="M39 18v23" stroke="#f2f4f7" stroke-width="2.6"/>',
	"depot": '<path d="M5 20 L24 7 L43 20 V42 H5 Z" fill="#59616d" stroke="#f2f4f7" stroke-width="2.4" stroke-linejoin="round"/><rect x="13" y="24" width="22" height="18" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/><path d="M13 30h22M13 36h22" stroke="#f2f4f7" stroke-width="1.6"/>',
	"bus": '<rect x="5" y="11" width="38" height="24" rx="5" fill="#e5484d" stroke="#f2f4f7" stroke-width="2.2"/><rect x="9" y="15" width="30" height="9" rx="2" fill="#bfe3ff"/><path d="M19 15v9M29 15v9" stroke="#e5484d" stroke-width="2"/><circle cx="14" cy="37" r="4.5" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/><circle cx="34" cy="37" r="4.5" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/>',
	"truck": '<rect x="3" y="12" width="26" height="21" rx="2" fill="#f5a524" stroke="#f2f4f7" stroke-width="2.2"/><path d="M29 18h9l7 8v7H29Z" fill="#3d8bfd" stroke="#f2f4f7" stroke-width="2.2" stroke-linejoin="round"/><rect x="33" y="21" width="6" height="5" fill="#bfe3ff"/><circle cx="12" cy="36" r="4.5" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/><circle cx="37" cy="36" r="4.5" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/>',
	"train": '<rect x="10" y="5" width="28" height="31" rx="7" fill="#3d8bfd" stroke="#f2f4f7" stroke-width="2.2"/><rect x="14" y="10" width="20" height="11" rx="2" fill="#bfe3ff"/><circle cx="17" cy="28" r="2.6" fill="#ffe08a"/><circle cx="31" cy="28" r="2.6" fill="#ffe08a"/><path d="M15 36l-6 8M33 36l6 8M12 41h24" stroke="#f2f4f7" stroke-width="2.6"/>',
	"tram": '<path d="M24 3v6M14 3h20" stroke="#f2f4f7" stroke-width="2.4"/><rect x="11" y="9" width="26" height="28" rx="6" fill="#30a46c" stroke="#f2f4f7" stroke-width="2.2"/><rect x="15" y="13" width="18" height="12" rx="2" fill="#bfe3ff"/><circle cx="17" cy="31" r="2.3" fill="#ffe08a"/><circle cx="31" cy="31" r="2.3" fill="#ffe08a"/><path d="M8 44h32M16 37l-3 7M32 37l3 7" stroke="#f2f4f7" stroke-width="2.4"/>',
	"metro": '<circle cx="24" cy="24" r="19" fill="#8e4ec6" stroke="#f2f4f7" stroke-width="2.4"/><path d="M13 33V15l11 12 11-12v18" fill="none" stroke="#f2f4f7" stroke-width="4.5" stroke-linejoin="round" stroke-linecap="round"/>',
	"ship": '<path d="M6 28h36l-5 12H11Z" fill="#3d8bfd" stroke="#f2f4f7" stroke-width="2.2" stroke-linejoin="round"/><rect x="15" y="17" width="18" height="11" fill="#f2f4f7"/><rect x="21" y="7" width="6" height="10" fill="#e5484d" stroke="#f2f4f7" stroke-width="1.6"/><path d="M4 44q5-4 10 0t10 0 10 0 10 0" fill="none" stroke="#7cc4ff" stroke-width="2.4"/>',
	"plane": '<path d="M24 3c2.2 0 3.4 3 3.4 7v8L45 29v4.5L27.4 28v9l5.6 4.2V45L24 42.5 15 45v-3.8l5.6-4.2v-9L3 33.5V29l17.6-11v-8c0-4 1.2-7 3.4-7Z" fill="#f2f4f7" stroke="#1b2430" stroke-width="1.6" stroke-linejoin="round"/>',
	"signal_block": '<rect x="21" y="20" width="6" height="26" fill="#9aa4b0"/><rect x="14" y="2" width="20" height="22" rx="4" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/><circle cx="24" cy="9" r="4.2" fill="#e5484d"/><circle cx="24" cy="18" r="4.2" fill="#30a46c"/>',
	"signal_path": '<rect x="21" y="20" width="6" height="26" fill="#9aa4b0"/><rect x="14" y="2" width="20" height="22" rx="4" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/><circle cx="24" cy="9" r="4.2" fill="#e5484d"/><circle cx="24" cy="18" r="4.2" fill="#30a46c"/><rect x="13" y="27" width="22" height="7" rx="1.5" fill="#f2f4f7"/>',
	"signal_oneway": '<rect x="21" y="20" width="6" height="26" fill="#9aa4b0"/><rect x="14" y="2" width="20" height="22" rx="4" fill="#1b2430" stroke="#f2f4f7" stroke-width="2"/><circle cx="24" cy="9" r="4.2" fill="#e5484d"/><circle cx="24" cy="18" r="4.2" fill="#30a46c"/><path d="M8 31h22v-5l10 8-10 8v-5H8Z" fill="#f5a524" stroke="#1b2430" stroke-width="1.4"/>',
	"help": '<circle cx="24" cy="24" r="19" fill="#3d8bfd" stroke="#f2f4f7" stroke-width="2.4"/><path d="M17.5 18.5q0-7 6.5-7t6.5 6.5q0 4-4.5 6t-2 7" fill="none" stroke="#f2f4f7" stroke-width="4.2" stroke-linecap="round"/><circle cx="24" cy="36.5" r="2.8" fill="#f2f4f7"/>',
	"terrain": '<path d="M2 40 L16 16 L24 27 L32 10 L46 40Z" fill="#7a9a52" stroke="#f2f4f7" stroke-width="2.2" stroke-linejoin="round"/><path d="M27 18 L32 10 L37 20" fill="#f2f4f7"/>',
	"raise": '<path d="M4 42 L24 30 L44 42Z" fill="#7a9a52" stroke="#f2f4f7" stroke-width="2"/><path d="M24 4v20M15 13l9-9 9 9" fill="none" stroke="#30a46c" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>',
	"lower": '<path d="M4 42 L24 30 L44 42Z" fill="#7a9a52" stroke="#f2f4f7" stroke-width="2"/><path d="M24 4v20M15 15l9 9 9-9" fill="none" stroke="#e5484d" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>',
	"level": '<path d="M4 30h40v12H4Z" fill="#7a9a52" stroke="#f2f4f7" stroke-width="2"/><path d="M6 20h36M12 12l-6 8 6 8M36 12l6 8-6 8" fill="none" stroke="#f5a524" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>',
	"trees": '<path d="M16 4 L5 26h22Z" fill="#30a46c" stroke="#f2f4f7" stroke-width="2" stroke-linejoin="round"/><rect x="14" y="26" width="4" height="10" fill="#c49a6c"/><circle cx="34" cy="22" r="11" fill="#46b06a" stroke="#f2f4f7" stroke-width="2"/><rect x="32" y="32" width="4" height="12" fill="#c49a6c"/>',
	"buyland": '<path d="M4 34 L24 24 L44 34 L24 44Z" fill="#7a9a52" stroke="#f2f4f7" stroke-width="2"/><path d="M14 30V8" stroke="#f2f4f7" stroke-width="2.6"/><path d="M14 8h16l-4 5 4 5H14Z" fill="#e5484d"/>',
	"sign": '<rect x="5" y="8" width="38" height="20" rx="3" fill="#f5a524" stroke="#f2f4f7" stroke-width="2.2"/><path d="M11 15h26M11 21h18" stroke="#1b2430" stroke-width="2.6"/><path d="M24 28v16" stroke="#f2f4f7" stroke-width="3"/>',
	"transmitter": '<path d="M24 4 L14 44M24 4 L34 44M17 30h14M19.5 20h9" stroke="#f2f4f7" stroke-width="2.6" fill="none"/><circle cx="24" cy="5" r="3" fill="#e5484d"/><path d="M8 8q-4 6 0 12M40 8q4 6 0 12" stroke="#7cc4ff" stroke-width="2.4" fill="none"/>',
	"lighthouse": '<path d="M17 44 L19 14h10l2 30Z" fill="#f2f4f7"/><path d="M18.3 34h11.4M18.9 24h10.2" stroke="#e5484d" stroke-width="5"/><rect x="18" y="7" width="12" height="7" fill="#ffd166" stroke="#f2f4f7" stroke-width="1.6"/><path d="M17 7 L24 2 L31 7Z" fill="#e5484d"/>',
	"hq": '<rect x="12" y="8" width="24" height="36" fill="#7a8796" stroke="#f2f4f7" stroke-width="2.2"/><path d="M16 14h4M28 14h4M16 21h4M28 21h4M16 28h4M28 28h4" stroke="#bfe3ff" stroke-width="3"/><rect x="21" y="34" width="6" height="10" fill="#1b2430"/><path d="M24 8V2h8l-2 2 2 2h-8" fill="#e5484d" stroke="#e5484d"/>',
	"bridge": '<path d="M2 22h44v5H2Z" fill="#9aa4b0" stroke="#f2f4f7" stroke-width="1.6"/><path d="M8 27v15M40 27v15M24 27v15" stroke="#9aa4b0" stroke-width="4"/><path d="M4 22 Q24 2 44 22" fill="none" stroke="#3d8bfd" stroke-width="3"/><path d="M14 22V13M24 22V9M34 22V13" stroke="#3d8bfd" stroke-width="2"/><path d="M2 44h44" stroke="#7cc4ff" stroke-width="3"/>',
	"tunnel": '<path d="M2 44 Q10 6 24 6 Q38 6 46 44Z" fill="#7a9a52" stroke="#f2f4f7" stroke-width="2"/><path d="M14 44V30a10 10 0 0 1 20 0v14Z" fill="#1b2430" stroke="#c0c4c8" stroke-width="3"/>',
	"road_dirt": '<path d="M14 44 L20 4 L28 4 L34 44 Z" fill="#9c7a52"/><path d="M14 44 L20 4M34 44 L28 4" stroke="#f2f4f7" stroke-width="2"/>',
	"road_fast": '<path d="M14 44 L20 4 L28 4 L34 44 Z" fill="#3a3f47"/><path d="M14 44 L20 4M34 44 L28 4" stroke="#f2f4f7" stroke-width="2"/><path d="M23 6v36M25 6v36" stroke="#f5d90a" stroke-width="1.4"/><path d="M6 10h8l-4-6Z" fill="#30a46c"/>',
	"convert": '<path d="M8 18a16 16 0 0 1 30-6M40 30a16 16 0 0 1-30 6" fill="none" stroke="#f2f4f7" stroke-width="3.4" stroke-linecap="round"/><path d="M38 4v9h-9M10 44v-9h9" fill="none" stroke="#f5a524" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/>',
	"oneway": '<rect x="4" y="14" width="40" height="20" rx="3" fill="#3d8bfd" stroke="#f2f4f7" stroke-width="2.2"/><path d="M10 24h22M26 18l8 6-8 6" fill="none" stroke="#f2f4f7" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"/>',
	"bus_stop": '<rect x="6" y="6" width="22" height="22" rx="11" fill="#30a46c" stroke="#f2f4f7" stroke-width="2"/><text x="17" y="22" font-size="13" font-family="sans-serif" font-weight="bold" fill="#f2f4f7" text-anchor="middle">B</text><path d="M17 28v16" stroke="#f2f4f7" stroke-width="2.6"/><rect x="26" y="30" width="18" height="10" rx="2" fill="#e5484d"/>',
	"truck_stop": '<rect x="4" y="22" width="40" height="8" fill="#9aa4b0" stroke="#f2f4f7" stroke-width="1.8"/><path d="M4 30h40" stroke="#f5a524" stroke-width="3"/><rect x="10" y="8" width="16" height="14" fill="#c49a6c" stroke="#f2f4f7" stroke-width="1.6"/><rect x="28" y="12" width="12" height="10" fill="#c49a6c" stroke="#f2f4f7" stroke-width="1.6"/>',
	"bay": '<path d="M4 40h40M4 30h12l6-10h20" fill="none" stroke="#f2f4f7" stroke-width="3"/><rect x="24" y="8" width="16" height="10" rx="2" fill="#3d8bfd"/>',
	"waypoint": '<path d="M15 44 L20 4M33 44 L28 4" stroke="#f2f4f7" stroke-width="3"/><path d="M13 38h22M16 20.5h16" stroke="#c49a6c" stroke-width="3.4"/><path d="M38 6v22" stroke="#f2f4f7" stroke-width="2.4"/><path d="M38 6h9l-3 4 3 4h-9" fill="#e5484d"/>',
	"rail_el": '<path d="M15 44 L20 10M33 44 L28 10" stroke="#f2f4f7" stroke-width="3"/><path d="M13 38h22M15 27h18M17 17h14" stroke="#c49a6c" stroke-width="3.4"/><path d="M6 4h36M24 4v6" stroke="#f5d90a" stroke-width="2.6"/><path d="M30 14l-4 7h5l-4 7" fill="none" stroke="#f5d90a" stroke-width="2.4"/>',
	"tram_track": '<path d="M8 44 L16 4M18 44 L22 4M30 44 L26 4M40 44 L32 4" stroke="#f2f4f7" stroke-width="2.6"/><path d="M10 34h28M13 20h22" stroke="#c49a6c" stroke-width="3"/>',
	"bulldoze": '<path d="M9 9l30 30M39 9L9 39" stroke="#e5484d" stroke-width="7" stroke-linecap="round"/>',
	"lines": '<path d="M16 11h26M16 24h26M16 37h26" stroke="#f2f4f7" stroke-width="4" stroke-linecap="round"/><circle cx="8" cy="11" r="3.5" fill="#e5484d"/><circle cx="8" cy="24" r="3.5" fill="#3d8bfd"/><circle cx="8" cy="37" r="3.5" fill="#30a46c"/>',
	"eye": '<path d="M3 24q21-26 42 0-21 26-42 0Z" fill="none" stroke="#f2f4f7" stroke-width="3" stroke-linejoin="round"/><circle cx="24" cy="24" r="7.5" fill="#7cc4ff" stroke="#f2f4f7" stroke-width="2.4"/>',
	"money": '<circle cx="24" cy="24" r="19" fill="#f5a524" stroke="#f2f4f7" stroke-width="2.4"/><path d="M15 14v20M15 25l9-11M17 23l9 11M34 22q-5-3-6.5 2.5T34 32" fill="none" stroke="#1b2430" stroke-width="3.2" stroke-linecap="round"/>',
	"menu": '<path d="M7 12h34M7 24h34M7 36h34" stroke="#f2f4f7" stroke-width="5" stroke-linecap="round"/>',
	"city": '<rect x="6" y="20" width="12" height="24" fill="#aab4c0"/><rect x="20" y="6" width="12" height="38" fill="#f2f4f7"/><rect x="34" y="26" width="9" height="18" fill="#aab4c0"/><path d="M23 12h6M23 19h6M23 26h6M23 33h6M9 26h6M9 33h6" stroke="#3d8bfd" stroke-width="3"/>',
}

static func tex(name: String, px := 96) -> ImageTexture:
	var key := "%s/%d" % [name, px]
	if _cache.has(key):
		return _cache[key]
	var img := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48">%s</svg>' % SVG.get(name, SVG["select"])
	img.load_svg_from_string(svg, px / 48.0)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t
