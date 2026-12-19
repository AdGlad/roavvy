#!/usr/bin/env python3
"""Build the Heritage Daily alias table (M372, ADR-200).

Writes apps/mobile_flutter/assets/geodata/whs_aliases.json:

    {"version": 1, "aliases": {"274": ["Machu Picchu", ...], ...}}

Aliases only help the guess search FIND a site; a guess is still matched by
site id (the autocomplete pick carries it). A wrong or loose alias can only
show an extra suggestion, never mark a wrong site correct.

Sources (all offline; no network):
  1. Derived from the official names in whs_sites.json:
     - HTML tags removed ("Ulu<U>r</U>u-Kata Tju<U>t</U>a" -> "Uluru-Kata Tjuta ...")
     - bracketed names ("Hiroshima Peace Memorial (Genbaku Dome)" -> "Genbaku Dome",
       "(formerly Victoria Terminus)" -> "Victoria Terminus") and the name
       without the brackets ("Pont du Gard")
     - parts around " / " ("Mosi-oa-Tunya / Victoria Falls" -> both)
     - short heads/tails around " – ", ":" and "," ("Samarkand – Crossroad of
       Cultures" -> "Samarkand", "Acropolis, Athens" -> "Acropolis")
     - common UNESCO prefixes/suffixes dropped ("Historic Sanctuary of Machu
       Picchu" -> "Machu Picchu", "Yellowstone National Park" -> "Yellowstone")
  2. CURATED below: common/local names of ~150 well-known sites that the
     official name does not contain ("Colosseum", "Uluru", "Forbidden City").

To extend: add entries to CURATED (site id -> names; the expected-name
fragment guards against a wrong id), then run

    python3 tools/whs_aliases/build_whs_aliases.py

and commit the regenerated JSON. If whs_sites.json later carries its own
`aliases` lists (M376), the app merges both; this file stays separate so the
two never conflict.
"""

import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SITES = os.path.join(ROOT, "apps/mobile_flutter/assets/geodata/whs_sites.json")
OUT = os.path.join(ROOT, "apps/mobile_flutter/assets/geodata/whs_aliases.json")

# site id -> (fragment the official name must contain, [aliases])
CURATED = {
    "274": ("Machu Picchu", ["Machu Picchu"]),
    "252": ("Taj Mahal", ["Taj"]),
    "438": ("Great Wall", ["Great Wall of China", "Wanli Changcheng"]),
    "404": ("Acropolis", ["Parthenon", "Athens Acropolis"]),
    "91": ("Rome", ["Colosseum", "Rome", "Roman Forum", "Pantheon", "Trevi Fountain"]),
    "286": ("Vatican", ["Vatican", "St Peter's Basilica", "Sistine Chapel"]),
    "394": ("Venice", ["Venice", "Venezia"]),
    "86": ("Pyramid", ["Pyramids of Giza", "Giza Pyramids", "Great Pyramid", "Sphinx", "Saqqara"]),
    "87": ("Thebes", ["Luxor", "Valley of the Kings", "Karnak", "Luxor Temple"]),
    "88": ("Abu Simbel", ["Abu Simbel", "Philae"]),
    "89": ("Cairo", ["Old Cairo", "Islamic Cairo"]),
    "668": ("Angkor", ["Angkor Wat", "Angkor Thom", "Bayon", "Ta Prohm"]),
    "483": ("Chichen", ["Chichen Itza", "El Castillo"]),
    "414": ("Teotihuacan", ["Teotihuacán", "Pyramid of the Sun"]),
    "373": ("Stonehenge", ["Stonehenge", "Avebury"]),
    "75": ("Grand Canyon", ["Grand Canyon"]),
    "1": ("Galápagos", ["Galapagos", "Galápagos"]),
    "154": ("Great Barrier", ["Barrier Reef"]),
    "166": ("Sydney Opera", ["Opera House"]),
    "447": ("Kata Tju", ["Uluru", "Ayers Rock", "Kata Tjuta", "The Olgas"]),
    "403": ("Kilimanjaro", ["Mount Kilimanjaro", "Kili"]),
    "509": ("Victoria Falls", ["Victoria Falls", "Mosi-oa-Tunya"]),
    "314": ("Alhambra", ["Alhambra", "Granada", "Generalife"]),
    "320": ("Gaudí", ["Sagrada Familia", "Park Güell", "Casa Batlló", "Casa Milà", "Gaudi"]),
    "83": ("Versailles", ["Versailles", "Château de Versailles"]),
    "80": ("Mont-Saint-Michel", ["Mont Saint Michel"]),
    "600": ("Paris", ["Eiffel Tower", "Notre-Dame de Paris", "Louvre", "Seine"]),
    "545": ("Red Square", ["Moscow Kremlin", "Red Square", "St Basil's Cathedral"]),
    "439": ("Imperial Palaces", ["Forbidden City", "Palace Museum", "Mukden Palace"]),
    "441": ("First Qin", ["Terracotta Army", "Terracotta Warriors", "Mausoleum of Qin Shi Huang"]),
    "707": ("Potala", ["Potala Palace", "Lhasa", "Jokhang"]),
    "688": ("Kyoto", ["Kyoto", "Kinkaku-ji", "Golden Pavilion", "Kiyomizu-dera"]),
    "661": ("Himeji", ["Himeji Castle", "White Heron Castle"]),
    "1418": ("Fujisan", ["Mount Fuji", "Fuji"]),
    "592": ("Borobudur", ["Borobudur"]),
    "642": ("Prambanan", ["Prambanan"]),
    "672": ("Ha Long", ["Halong Bay", "Ha Long Bay"]),
    "715": ("Rapa Nui", ["Easter Island", "Moai"]),
    "355": ("Iguaçu", ["Iguazu Falls", "Iguaçu Falls", "Foz do Iguaçu"]),
    "303": ("Iguazu", ["Iguazu Falls", "Iguazú", "Cataratas del Iguazú"]),
    "1100": ("Rio de Janeiro", ["Christ the Redeemer", "Sugarloaf Mountain", "Copacabana"]),
    "273": ("Cuzco", ["Cusco", "Qosqo"]),
    "700": ("Nasca", ["Nazca Lines", "Nasca Lines"]),
    "64": ("Tikal", ["Tikal"]),
    "307": ("Statue of Liberty", ["Lady Liberty"]),
    "28": ("Yellowstone", ["Old Faithful"]),
    "308": ("Yosemite", ["El Capitan", "Half Dome"]),
    "304": ("Canadian Rocky", ["Banff", "Jasper", "Lake Louise", "Canadian Rockies"]),
    "114": ("Persepolis", ["Takht-e Jamshid"]),
    "115": ("Meidan", ["Naqsh-e Jahan Square", "Imam Square", "Isfahan"]),
    "23": ("Palmyra", ["Palmyra", "Tadmur"]),
    "326": ("Petra", ["Al-Khazneh", "Treasury", "Rose City"]),
    "1377": ("Wadi Rum", ["Valley of the Moon"]),
    "18": ("Lalibela", ["Lalibela"]),
    "829": ("Pompei", ["Pompeii", "Herculaneum", "Pompei"]),
    "174": ("Florence", ["Florence", "Firenze", "Duomo of Florence", "Uffizi"]),
    "395": ("Pisa", ["Leaning Tower of Pisa", "Pisa"]),
    "830": ("Amalfitana", ["Amalfi Coast", "Positano"]),
    "826": ("Cinque Terre", ["Cinque Terre"]),
    "1237": ("Dolomites", ["Dolomiti"]),
    "85": ("Vézère", ["Lascaux", "Lascaux Caves"]),
    "933": ("Loire", ["Loire Valley", "Châteaux of the Loire"]),
    "292": ("Cologne", ["Kölner Dom"]),
    "1726": ("Neuschwanstein", ["Neuschwanstein Castle", "Neuschwanstein"]),
    "996": ("Brugge", ["Bruges"]),
    "1349": ("Amsterdam", ["Amsterdam Canals", "Amsterdam"]),
    "616": ("Prague", ["Prague", "Praha", "Charles Bridge", "Prague Castle"]),
    "1033": ("Vienna", ["Vienna", "Wien"]),
    "786": ("Schönbrunn", ["Schönbrunn Palace", "Schonbrunn"]),
    "400": ("Budapest", ["Budapest", "Buda Castle"]),
    "95": ("Dubrovnik", ["Dubrovnik"]),
    "98": ("Plitvice", ["Plitvice Lakes"]),
    "455": ("Meteora", ["Meteora Monasteries"]),
    "356": ("Istanbul", ["Hagia Sophia", "Blue Mosque", "Topkapı Palace", "Istanbul"]),
    "357": ("Cappadocia", ["Cappadocia", "Göreme", "Goreme"]),
    "485": ("Pamukkale", ["Pamukkale", "Cotton Castle"]),
    "849": ("Troy", ["Troy", "Truva"]),
    "540": ("Saint Petersburg", ["St Petersburg", "Hermitage", "Winter Palace"]),
    "426": ("Westminster", ["Big Ben", "Houses of Parliament", "Westminster Abbey"]),
    "488": ("Tower of London", ["Tower of London"]),
    "728": ("Edinburgh", ["Edinburgh", "Edinburgh Castle", "Royal Mile"]),
    "369": ("Giant's Causeway", ["Giant's Causeway"]),
    "428": ("Bath", ["Bath", "Roman Baths"]),
    "757": ("Sceilg", ["Skellig Michael", "Skellig Islands"]),
    "311": ("Segovia", ["Aqueduct of Segovia"]),
    "383": ("Seville", ["Seville Cathedral", "Real Alcázar", "Giralda"]),
    "313": ("Cordoba", ["Mezquita", "Mosque-Cathedral of Córdoba", "Córdoba"]),
    "263": ("Belém", ["Jerónimos Monastery", "Belém Tower", "Torre de Belém"]),
    "723": ("Sintra", ["Sintra", "Pena Palace"]),
    "603": ("Samarkand", ["Registan", "Samarqand"]),
    "543": ("Itchan Kala", ["Khiva"]),
    "1329": ("Turaif", ["Diriyah", "Dir'iyah"]),
    "1293": ("Hegra", ["Mada'in Salih", "Madain Saleh", "AlUla"]),
    "246": ("Konârak", ["Konark", "Konark Sun Temple"]),
    "233": ("Qutb", ["Qutub Minar"]),
    "202": ("Sigiriya", ["Lion Rock", "Sigiriya Rock"]),
    "120": ("Sagarmatha", ["Mount Everest", "Everest", "Everest National Park"]),
    "121": ("Kathmandu", ["Kathmandu", "Durbar Square", "Swayambhunath", "Boudhanath"]),
    "666": ("Lumbini", ["Buddha's Birthplace"]),
    "944": ("Mountain Railways", ["Darjeeling Himalayan Railway", "Toy Train"]),
    "945": ("Chhatrapati", ["CST Mumbai", "Victoria Terminus"]),
    "1056": ("Mahabodhi", ["Bodh Gaya"]),
    "551": ("Te Wahipounamu", ["Fiordland", "Milford Sound", "Mount Cook", "Aoraki"]),
    "421": ("Tongariro", ["Tongariro Crossing", "Mount Ngauruhoe", "Mount Doom"]),
    "1094": ("Purnululu", ["Bungle Bungles"]),
    "917": ("Blue Mountains", ["Blue Mountains", "Three Sisters"]),
    "170": ("Fez", ["Fes", "Fes el Bali"]),
    "331": ("Marrakesh", ["Marrakech", "Jemaa el-Fnaa"]),
    "444": ("Ait-Ben-Haddou", ["Aït Benhaddou", "Ait Benhaddou"]),
    "26": ("Gorée", ["Goree Island"]),
    "1007": ("Cape Floral", ["Table Mountain", "Cape of Good Hope"]),
    "39": ("Ngorongoro", ["Ngorongoro Crater"]),
    "156": ("Serengeti", ["Serengeti"]),
    "173": ("Stone Town", ["Zanzibar"]),
    "364": ("Great Zimbabwe", ["Great Zimbabwe"]),
    "1432": ("Okavango", ["Okavango"]),
    "1430": ("Namib", ["Sossusvlei", "Namib Desert"]),
    "1263": ("Socotra", ["Socotra", "Dragon's Blood Trees"]),
    "385": ("Sana", ["Sanaa", "Sana'a"]),
    "547": ("Huangshan", ["Yellow Mountain", "Huangshan"]),
    "640": ("Wulingyuan", ["Zhangjiajie", "Avatar Mountains"]),
    "880": ("Summer Palace", ["Yiheyuan"]),
    "881": ("Temple of Heaven", ["Tiantan"]),
    "779": ("Leshan", ["Leshan Giant Buddha", "Mount Emei", "Emeishan"]),
    "1110": ("Macao", ["Macau", "Ruins of St Paul's"]),
    "776": ("Itsukushima", ["Miyajima", "Floating Torii"]),
    "775": ("Hiroshima", ["Atomic Bomb Dome", "A-Bomb Dome"]),
    "870": ("Nara", ["Nara", "Todai-ji"]),
    "913": ("Nikko", ["Nikko", "Toshogu"]),
    "1438": ("Trang An", ["Tràng An", "Ninh Binh"]),
    "949": ("My Son", ["Mỹ Sơn"]),
    "1328": ("Thang Long", ["Hanoi Citadel", "Imperial Citadel of Hanoi"]),
    "678": ("Hué", ["Hue", "Huế", "Hue Imperial City"]),
    "1587": ("Plain of Jars", ["Plain of Jars"]),
    "1588": ("Bagan", ["Pagan"]),
    "411": ("Palenque", ["Palenque"]),
    "415": ("Monte Albán", ["Monte Alban", "Oaxaca"]),
    "204": ("Havana", ["Havana", "La Habana", "Habana Vieja"]),
    "285": ("Cartagena", ["Cartagena de Indias", "Walled City of Cartagena"]),
    "2": ("Quito", ["Quito"]),
    "145": ("Los Glaciares", ["Perito Moreno Glacier", "Fitz Roy", "El Chaltén"]),
    "129": ("Copan", ["Copán"]),
    "300": ("Québec", ["Quebec City", "Old Quebec", "Vieux-Québec"]),
    "4": ("Meadows", ["L'Anse aux Meadows", "Vinland"]),
    "130": ("Hypogeum", ["Hal Saflieni", "Hypogeum"]),
    "131": ("Valletta", ["Valletta"]),
    "946": ("Mostar", ["Stari Most", "Mostar Bridge"]),
    "1152": ("Þingvellir", ["Thingvellir"]),
    "1604": ("Vatnajökull", ["Vatnajokull"]),
    "1195": ("Geirangerfjord", ["Norwegian Fjords", "Geiranger", "Nærøyfjord"]),
    "1733": ("Minoan", ["Knossos", "Palace of Knossos"]),
    "29": ("Kraków", ["Krakow", "Cracow", "Wawel"]),
    "31": ("Auschwitz", ["Auschwitz", "Auschwitz-Birkenau"]),
    "670": ("Matera", ["Sassi di Matera", "Matera"]),
    "1427": ("Etna", ["Etna", "Mongibello"]),
    "1255": ("Twyfelfontein", ["Twyfelfontein"]),
}

PREFIXES = [
    "historic sanctuary of", "historic centre of the city of", "historic centre of",
    "historic center of", "historic city of", "historic town of", "historic district of",
    "historic quarter of the", "historic monuments of ancient", "historic monuments of",
    "historic villages of", "historic areas of", "archaeological site of",
    "archaeological areas of", "archaeological ensemble of", "archaeological monuments of",
    "old town of", "old towns of", "old city of", "old walled city of", "the old city of",
    "city of", "town of", "pre-hispanic city of", "pre-hispanic town of", "ancient city of",
    "ancient cities of", "sacred city of", "medina of", "site of", "ruins of",
    "hanseatic city of", "hanseatic town of", "the", "rock-hewn churches,",
    "medieval city of", "fortress of", "royal domain of", "monastery of", "temple of",
    "group of monuments at", "maya site of", "seventeenth-century canal ring area of",
]
SUFFIXES = [
    "national park", "national parks", "national monument", "conservation area",
    "protected area", "protected areas", "archaeological site", "nature reserve",
    "state historic site", "national historic site", "historic centre",
    "temple compounds", "scenic area", "and its bay", "and its lagoon",
]
GENERIC = {
    "old", "town", "city", "centre", "center", "historic", "archaeological", "site",
    "sites", "segment", "western", "eastern", "northern", "southern", "extension",
    "danger", "list", "the", "of", "and", "reserve", "cultural", "monuments",
}
LEAD_IN = re.compile(r"^(formerly known as|formerly|modern name|also known as|the)\s+", re.I)


def clean(s):
    s = re.sub(r"<[^>]*>", "", s)
    s = s.replace("“", "").replace("”", "").replace('"', "")
    s = re.sub(r"\s+", " ", s).replace(" ,", ",")
    return s.strip(" ,;:-–")


def norm(s):
    return re.sub(r"[^a-z0-9]+", " ", s.lower()).strip()


def words(s):
    return len(s.split())


def usable(s):
    n = norm(s)
    if len(n) < 4:
        return False
    toks = n.split()
    if not any(re.search(r"[a-z]{3}", t) for t in toks):
        return False  # "1940-1945"
    return not all(t in GENERIC for t in toks)


def derive(name):
    out = []
    base = clean(name)
    out.append(base)  # tag-free name (dropped later if equal to official)
    # Brackets
    for inner in re.findall(r"\(([^)]*)\)", base):
        inner = LEAD_IN.sub("", inner.strip())
        if "," in inner or " and " in inner:
            continue
        for part in inner.split(" / "):
            out.append(part)
    no_br = clean(re.sub(r"\([^)]*\)", "", base))
    if no_br != base:
        out.append(no_br)
    # Slash parts
    if " / " in no_br:
        parts = [p.strip() for p in no_br.split(" / ")]
        if all(words(p) <= 5 for p in parts):
            out.extend(parts)
    # Dash / colon / comma heads and tails
    for sep in (" – ", " - ", ": ", ", "):
        if sep in no_br:
            head, tail = no_br.split(sep, 1)
            if words(head) <= 4:
                out.append(head)
            if sep in (" – ", " - ") and words(tail) <= 4:
                out.append(tail)
    # Prefix / suffix drops, applied to the name and to each head found so far
    for cand in list(out):
        low = cand.lower()
        for p in PREFIXES:
            if low.startswith(p + " "):
                rest = cand[len(p) + 1:].strip()
                rest = re.split(r",| – | - |: ", rest)[0].strip()
                if words(rest) <= 4:
                    out.append(rest)
                break
        for sfx in SUFFIXES:
            if low.endswith(" " + sfx):
                out.append(cand[: -len(sfx) - 1].strip())
                break
    return out


def main():
    sites = json.load(open(SITES, encoding="utf-8"))
    by_id = {}
    for s in sites:
        by_id.setdefault(s["siteId"], s["name"])

    table = {}

    def add(sid, alias):
        alias = clean(alias)
        if not usable(alias):
            return
        if norm(alias) == norm(by_id[sid]):
            return
        lst = table.setdefault(sid, [])
        if norm(alias) not in {norm(a) for a in lst}:
            lst.append(alias)

    for sid, name in by_id.items():
        for a in derive(name):
            add(sid, a)

    errors = []
    for sid, (frag, names) in CURATED.items():
        if sid not in by_id:
            errors.append(f"{sid}: not in dataset ({names[0]})")
            continue
        if frag and norm(frag) not in norm(clean(by_id[sid])):
            errors.append(f"{sid}: expected '{frag}' in '{by_id[sid]}'")
            continue
        for a in names:
            add(sid, a)
    if errors:
        print("Curated entries that need fixing:\n  " + "\n  ".join(errors), file=sys.stderr)
        sys.exit(1)

    ordered = {k: table[k] for k in sorted(table, key=lambda x: int(x)) if table[k]}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump({"version": 1, "aliases": ordered}, f, ensure_ascii=False, indent=0, sort_keys=False)
        f.write("\n")
    total = sum(len(v) for v in ordered.values())
    print(f"Wrote {total} aliases for {len(ordered)} sites ({len(CURATED)} curated) -> {os.path.relpath(OUT, ROOT)}")


if __name__ == "__main__":
    main()
