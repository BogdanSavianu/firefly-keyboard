# /// script
# requires-python = ">=3.12"
# dependencies = ["pyarrow", "fsspec", "aiohttp", "requests"]
# ///
"""Makes the words of one more language, for the app to download: a pack.

    uv run Tools/words/pack.py count de [groups]     reads web text over the network, once; writes build/words/de-words.tsv, -pairs.tsv, -talk.tsv
    uv run Tools/words/pack.py build de              makes build/packs/de.pack from them
    uv run Tools/words/pack.py quiet de              marks the words of quiet.txt in a pack that is made, without the counts
    uv run Tools/words/pack.py sums                  writes the sizes and checksums of all packs into the keyboard

The counts are made like those of Romanian and English (`count.py`), in one pass instead of four. Pairs are counted for the words of Android's list and
for those an earlier pass found to be common, so count twice: the lists lack "é" in Portuguese and "vi" in Danish. The text is FineWeb-2's (ODC-By), the lists Android's (Apache 2.0). A pack is `words.lexicon` and
`words.pairs` of one language, one after the other: `KWPK`, the length of the first as a u32, then both.
"""

import base64
import collections
import gzip
import hashlib
import os
import re
import struct
import sys
import tempfile
import time
import unicodedata
import urllib.request
import zlib
from concurrent.futures import ProcessPoolExecutor

import build
import count

PACKS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../build/packs")
LISTS = "https://android.googlesource.com/platform/packages/inputmethods/LatinIME/+/refs/heads/main/dictionaries/{}_wordlist.combined.gz?format=TEXT"
# FineWeb-2's name, Android's, the letters beside a to z, and words of somebody who speaks to somebody: messages have them, shops don't.
LANGUAGES = {
    "de": ("deu", "de", "äöüß", "ich mich mir mein meine meinen du dich dir dein deine deinen bin bist hab hast kannst willst danke hallo tschüss ja nein"),
    "fr": ("fra", "fr", "àâæçéèêëîïôœùûüÿ", "je j'ai j'suis moi mon ma mes me m'a tu t'as t'es toi ton ta tes te salut merci ouais oui coucou"),
    "es": ("spa", "es", "áéíóúüñ", "yo me mi mis mí conmigo tú tu tus te ti contigo soy estoy tengo quiero eres estás tienes quieres hola gracias vale sí"),
    "it": ("ita", "it", "àèéìíîòóùú", "io mi mio mia miei me tu ti tuo tua tuoi te sono ho voglio sei hai vuoi ciao grazie sì"),
    "pt": ("por", "pt_BR", "áâãàçéêíóôõúü", "eu me meu minha meus mim comigo você tu te teu tua contigo sou estou tenho quero oi olá obrigado obrigada tá né"),
    "nl": ("nld", "nl", "áäçèéêëïóöüú", "ik me mij mijn jij je jou jouw ben heb wil bent hebt hoi hallo dankje doei ja nee"),
    "pl": ("pol", "pl", "ąćęłńóśźż", "ja mnie mi mój moja moje mną ty ciebie cię ci twój twoja tobą jestem mam chcę jesteś masz chcesz cześć dzięki tak nie"),
    "sv": ("swe", "sv", "åäöéàü", "jag mig mej min mitt mina du dig dej din ditt dina hej tack ja nej"),
    "da": ("dan", "da", "æøåéü", "jeg mig min mit mine du dig din dit dine hej tak ja nej"),
    "nb": ("nob", "nb", "æøåéèòôó", "jeg meg min mitt mine du deg din ditt dine hei takk ja nei"),
    "cs": ("ces", "cs", "áčďéěíňóřšťúůýž", "já mě mně můj moje moji mi ty tě tebe tvůj tvoje ti jsem mám chci jsi máš chceš ahoj děkuju díky ano ne"),
}
KEPT = 60_000
# A page with this many of them in a hundred words sells something that messages are not about. Swedish, Danish and Norwegian have many.
SOLD = re.compile(r"porn|escort|eskort|\bxxx|milf|dating|dejting|datingsid|casino|slots?\b|shemale|swinger|sex(?:leks|treff|kontakt|cam)|knull|webcam")
# "l'homme" is "homme", unless the list has it whole ("aujourd'hui", "c'est").
ELIDED = {"fr": re.compile(r"(?:[cdjlmnst]|qu|jusqu|lorsqu|puisqu)'(?=.)"), "it": re.compile(r"(?:[cdlmnstv]|un|dell|all|dall|nell|sull|quell|quest|coll|bell|sant)'(?=.)")}


def listed(language):
    """Android's words with how common each is, 0 to 255."""
    path = f"{build.BUILD}/{language}_wordlist.combined.gz"
    if not os.path.exists(path):
        with urllib.request.urlopen(LISTS.format(LANGUAGES[language][1])) as page, open(path, "wb") as file:
            file.write(base64.b64decode(page.read()))
    words = {}
    with gzip.open(path, "rt") as file:
        for line in file:
            if match := re.match(r" word=([^,]+),f=(\d+)", line):
                words[match[1]] = int(match[2])
    return words


def common(language):
    """Words the list lacks although an earlier pass found them everywhere, without the English ones."""
    path = f"{build.BUILD}/{language}-words.tsv"
    if not os.path.exists(path):
        return set()
    spelled, english = re.compile(f"[a-z{LANGUAGES[language][2]}]+(?:'[a-z{LANGUAGES[language][2]}]+)*"), {}
    for word, (p, _) in build.lexicon(build.ENGLISH).items():
        english[word] = p
    counted = [(line.split("\t")[0], int(line.split("\t")[1])) for line in open(path)]
    total = sum(n for _, n in counted)
    return {word for word, n in counted[:40_000] if spelled.fullmatch(word) and len(word) > 1 and n / total > 0.05 * english.get(word, 0)}


def part(job):
    """Words, and pairs of all sentences and of those in which somebody speaks, from some of the file."""
    language, groups, kept, speaker, whole_words = job
    elided = ELIDED.get(language)
    import fsspec
    import pyarrow.parquet as pq

    url = f"{count.HOST}/fineweb-2/resolve/main/data/{LANGUAGES[language][0]}_Latn/train/000_00000.parquet"
    file = pq.ParquetFile(fsspec.open(url, block_size=2**22).open())
    every, capital, shouted, middle, pairs, talk = (collections.Counter() for _ in range(6))
    pages = 0
    for group in groups:
        for text in file.read_row_group(group, columns=["text"]).column(0).to_pylist():
            text = count.clean(text)
            if len(text) < 300:
                continue
            if 100 * sum(1 for _ in SOLD.finditer(text.lower())) > text.count(" "):
                continue
            pages += 1
            page, all_, spoken, sentence = collections.Counter(), collections.Counter(), collections.Counter(), []
            before, speaks = "^", False
            for word, first in count.words(text):
                lower = word.lower()
                if elided and "'" in lower and lower not in whole_words and (head := elided.match(lower)):
                    speaks = speaks or lower in speaker
                    page[head.group()] += 1
                    lower, word = lower[head.end() :], word[head.end() :]
                page[lower] += 1
                if first:
                    all_.update(sentence)
                    if speaks:
                        spoken.update(sentence)
                    before, speaks, sentence = "^", False, []
                else:
                    middle[lower] += 1
                    capital[lower] += word[0].isupper()
                    shouted[lower] += len(word) > 1 and word.isupper()
                speaks = speaks or lower in speaker
                if before in kept and lower in kept:
                    sentence.append((before, lower))
                before = lower
            all_.update(sentence)
            if speaks:
                spoken.update(sentence)
            for whole, own in ((every, page), (pairs, all_), (talk, spoken)):
                whole.update({key: min(n, count.PER_PAGE) for key, n in own.items()})
    return pages, every, capital, shouted, middle, pairs, talk


def counts(language, groups):
    import fsspec
    import pyarrow.parquet as pq

    start, words = time.time(), listed(language)
    kept = {word.lower() for word in sorted(words, key=words.get, reverse=True)[:KEPT]} | {word.lower() for word in words if len(word) == 1} | common(language) | {"^"}
    kept |= {word + "-" for word in [*kept]}
    speaker = set(LANGUAGES[language][3].split())
    url = f"{count.HOST}/fineweb-2/resolve/main/data/{LANGUAGES[language][0]}_Latn/train/000_00000.parquet"
    total = pq.ParquetFile(fsspec.open(url).open()).metadata.num_row_groups
    chosen = list(range(0, total, max(total // groups, 1)))[:groups]
    whole_words = {word.lower() for word in words if "'" in word}
    jobs = [(language, chosen[i : i + 5], kept, speaker, whole_words) for i in range(0, len(chosen), 5)]
    pages, sums = 0, [collections.Counter() for _ in range(6)]
    with ProcessPoolExecutor(5) as pool:
        for done, (seen, *found) in enumerate(pool.map(part, jobs), 1):
            pages += seen
            for sum_, one in zip(sums, found):
                sum_.update(one)
            if done % 12 == 0:
                for at in (4, 5):
                    if len(sums[at]) > 8_000_000:
                        sums[at] = collections.Counter({pair: n for pair, n in sums[at].items() if n > 1})
    every, capital, shouted, middle, pairs, talk = sums
    with open(f"{build.BUILD}/{language}-words.tsv", "w") as file:
        for word, n in every.most_common():
            if n >= 3:
                file.write(f"{word}\t{n}\t{middle[word]}\t{capital[word]}\t{shouted[word]}\n")
    for name, found, least in (("pairs", pairs, 3), ("talk", talk, 2)):
        with open(f"{build.BUILD}/{language}-{name}.tsv", "w") as file:
            for (before, word), n in found.most_common():
                if n >= least:
                    file.write(f"{before}\t{word}\t{n}\n")
    print(f"{language}: {total} groups there, {pages} pages, {sum(every.values())} words, {sum(n >= 3 for n in pairs.values())} pairs, {time.time() - start:.0f} s", flush=True)


def bare(language):
    """Each letter with an accent as somebody types it who leaves the accent out."""
    apart = {"ß": "ss", "æ": "ae", "œ": "oe", "ø": "o", "ł": "l", "đ": "d"}
    return str.maketrans({c: apart.get(c) or unicodedata.normalize("NFD", c)[0] for c in LANGUAGES[language][2]})


def chosen(language):
    """The words that go in: Android's when the web has them too, names and new words that are common, and rare ones that are no slips."""
    letters = "a-z" + LANGUAGES[language][2]
    build.SPELLED, build.BARE = re.compile(f"[{letters}]+(?:'[{letters}]+)*"), bare(language)
    found, forms, english = build.merged(build.counted(language)), collections.defaultdict(set), {}
    for word in listed(language):
        forms[word.lower()].add(word)
    total = sum(c[0] for c in found.values())
    for word, (p, _) in build.lexicon(build.ENGLISH).items():
        english[word] = p
    share, words, head = total / 1e8, {}, ELIDED.get(language)
    accented = collections.Counter()
    for word in forms:
        if (plain := word.translate(build.BARE)) != word:
            accented[plain] = max(accented[plain], found.get(word, (0,))[0])
    for word, c in found.items():
        if head and word.endswith("'") and head.match(word + "a") and c[0] >= 100 * share:
            words[word] = c[0], 0
        if not build.SPELLED.fullmatch(word):
            continue
        n, look = c[0], build.style(c)
        if word not in forms and accented.get(word, 0) > 2 * n:
            # Many pages leave accents out: "ecole" is no word beside "école", nor a name since "Ecole" begins some.
            continue
        if word in forms:
            if word not in forms[word]:
                # "Haus" is never written small, and "NATO" always so.
                look = look or (build.SHOUTED if all(form.isupper() and len(form) > 1 for form in forms[word]) else build.CAPITAL)
            else:
                look = 0
            words[word] = n, look
        elif len(word) == 2 and n >= 10_000 * share and set(word.translate(build.BARE)) & set("aeiouy") and n / total > 0.05 * english.get(word, 0):
            words[word] = n, look
        elif look and n >= 16 * share and len(word) > 1 or n >= 120 * share and len(word) > 2 and n / total > 0.05 * english.get(word, 0):
            if look or not build.misspelled(word, n, forms, found):
                words[word] = n, look
    names = {word for word in words if word in found and build.is_name(found[word])}
    return build.with_rare(language, words, {*words}, english), names


def make(language):
    # Stricter than for Romanian and English, whose glued words are looked for.
    build.RARE = 50
    words, names = chosen(language)
    quiet = build.quiet("en", language)
    rude = {word for word in words if quiet.fullmatch(word.removesuffix("'s"))}
    with gzip.open(f"{build.BUILD}/{language}_wordlist.combined.gz", "rt") as file:
        for line in file:
            # The list marks everyday words too, like "kommen".
            if "possibly_offensive=true" in line and (match := re.match(r" word=([^,]+),f=(\d+)", line)) and int(match[2]) < 110:
                rude.add(match[1].lower())
    everyday = build.everyday(language)
    rude = {word for word in rude if not everyday.fullmatch(word)}
    with tempfile.TemporaryDirectory() as folder:
        build.write({language: words}, folder, 10, names, rude)
        one, other = (open(f"{folder}/words.{part}", "rb").read() for part in ("lexicon", "pairs"))
    whole = b"KWPK" + struct.pack("<I", len(one)) + one + other
    pressed = save(language, whole)
    print(f"{language}: {len(rude)} never offered, {len(whole) / 1e6:.1f} MB, {len(pressed) / 1e6:.1f} to download, {hashlib.sha256(pressed).hexdigest()}")


def quieten(language):
    """Marks what quiet.txt names in a pack that is already made, or takes the mark away, without counting anew. Nothing else in it changes."""
    with open(f"{PACKS}/{language}.pack", "rb") as file:
        whole = bytearray(zlib.decompress(file.read(), -15))
    quiet, everyday, spelled = build.quiet("en", language), build.everyday(language), struct.unpack_from("<I", whole, 16)[0]
    alphabet, nodes = whole[20 : 20 + spelled].decode().split("\n"), 8 + (12 + spelled + 7) // 8 * 8
    marked, freed, left = [], [], [(0, "")]
    while left:
        node, word = left.pop()
        at = nodes + node * 8
        if whole[at + 1] and not whole[at + 3] & build.QUIET and quiet.fullmatch(word.removesuffix("'s")):
            whole[at + 3] |= build.QUIET
            marked.append(word)
        elif whole[at + 1] and whole[at + 3] & build.QUIET and everyday.fullmatch(word):
            whole[at + 3] &= ~build.QUIET
            freed.append(word)
        child = struct.unpack_from("<I", whole, at + 4)[0]
        while child:
            at = nodes + child * 8
            left.append((child, word + alphabet[whole[at]]))
            child = 0 if whole[at + 3] & 1 else child + 1
    save(language, whole)
    print(f"{language}: {len(marked)} more never offered, {len(freed)} offered again")


def save(language, whole):
    # As `NSData.decompressed(using: .zlib)` reads it.
    press = zlib.compressobj(9, zlib.DEFLATED, -15)
    pressed = press.compress(bytes(whole)) + press.flush()
    os.makedirs(PACKS, exist_ok=True)
    with open(f"{PACKS}/{language}.pack", "wb") as file:
        file.write(pressed)
    return pressed


def sums():
    """The app only takes a download that is exactly one of these."""
    lines = []
    for language in LANGUAGES:
        if os.path.exists(f"{PACKS}/{language}.pack"):
            data = open(f"{PACKS}/{language}.pack", "rb").read()
            lines.append(f'        "{language}": .init(bytes: {len(data):_}, sha256: "{hashlib.sha256(data).hexdigest()}"),\n')
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../Packages/KeyboardModel/Sources/KeyboardModel/LanguagePacks.swift"), "w") as file:
        file.write("/// The size and checksum of each download, written by Tools/words/pack.py.\nenum LanguagePacks {\n    static let all: [String: KeyboardLanguage.Pack] = [\n")
        file.write("".join(lines) + "    ]\n}\n")


if __name__ == "__main__":
    if sys.argv[1] == "sums":
        sums()
    elif sys.argv[1] == "quiet":
        for language in sys.argv[2:]:
            quieten(language)
    elif sys.argv[1] == "build":
        for language in sys.argv[2:]:
            make(language)
    else:
        counts(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 400)
