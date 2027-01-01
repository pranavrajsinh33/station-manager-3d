"""Generate modular trilingual (Gujarati, Hindi, English) Indian Railways PA clips.

Each event stitches:
  {lang}/train_{kind}.ogg  -> Attention intro + train number + train name
  {lang}/{event}.ogg       -> Arrival / platform change / non-stop / departure / delay

Plus standalone {lang}/safety.ogg.

Applies a subtle platform PA speaker EQ and short hall echo via ffmpeg,
exporting compact mono 24 kHz Vorbis OGG files to Audio/PA/{gu,hi,en}/.

Requires: edge-tts, ffmpeg.
"""
import asyncio
import os
import subprocess
import tempfile
from pathlib import Path

import edge_tts

ROOT = Path(__file__).resolve().parents[1]
OUT_ROOT = ROOT / "Audio/PA"
PA_FILTER = "silenceremove=start_periods=1:start_threshold=-40dB:stop_periods=-1:stop_duration=0.18:stop_threshold=-40dB,highpass=f=220,lowpass=f=4800,aecho=0.8:0.88:45|95:0.15|0.08,volume=1.18"

VOICES = {
    "gu": "gu-IN-DhwaniNeural",
    "hi": "hi-IN-SwaraNeural",
    "en": "en-IN-NeerjaNeural",
}

GU_NUM = {1: "એક", 2: "બે", 3: "ત્રણ", 4: "ચાર", 5: "પાંચ", 6: "છ", 7: "સાત", 8: "આઠ"}
HI_NUM = {1: "एक", 2: "दो", 3: "तीन", 4: "चार", 5: "पांच", 6: "छह", 7: "सात", 8: "आठ"}
EN_NUM = {1: "one", 2: "two", 3: "three", 4: "four", 5: "five", 6: "six", 7: "seven", 8: "eight"}

TRAINS = {
    "gu": {
        "local": "ગાડી નંબર છ નવ એક શૂન્ય બે અમદાવાદ વડોદરા મેમુ",
        "express": "ગાડી નંબર એક બે નવ ત્રણ ત્રણ કર્ણાવતી એક્સપ્રેસ",
        "rajdhani": "ગાડી નંબર એક બે નવ પાંચ સાત સ્વર્ણ જયંતિ રાજધાની",
        "vande": "ગાડી નંબર બે શૂન્ય નવ શૂન્ય એક વંદે ભારત",
        "goods": "માલગાડી ડબલ્યુ એ જી નવ",
        "sleeper": "ગાડી નંબર એક બે નવ એક પાંચ આશ્રમ એક્સપ્રેસ",
        "shatabdi": "ગાડી નંબર એક બે શૂન્ય શૂન્ય નવ શતાબ્દી એક્સપ્રેસ",
        "charter": "ગાડી નંબર આઠ બે નવ શૂન્ય એક તેજસ એક્સપ્રેસ",
        "gatimaan": "ગાડી નંબર એક બે નવ શૂન્ય એક ગુજરાત મેઇલ",
        "superfast": "ગાડી નંબર એક બે છ પાંચ પાંચ નવજીવન એક્સપ્રેસ",
        "duronto": "ગાડી નંબર એક બે બે છ આઠ દુરંતો એક્સપ્રેસ",
        "intercity": "ગાડી નંબર બે બે નવ પાંચ નવ ઇન્ટરસિટી એક્સપ્રેસ",
        "memu_annd": "ગાડી નંબર છ નવ એક એક છ આણંદ મેમુ",
        "memu_vg": "ગાડી નંબર છ નવ એક આઠ પાંચ વિરમગામ મેમુ",
        "memu_gnc": "ગાડી નંબર છ નવ એક ત્રણ એક ગાંધીનગર મેમુ",
        "memu_cross": "ગાડી નંબર છ નવ એક નવ એક આણંદ ગાંધીનગર મેમુ",
    },
    "hi": {
        "local": "गाड़ी संख्या छह नौ एक शून्य दो अहमदाबाद वडोदरा मेमू",
        "express": "गाड़ी संख्या एक दो नौ तीन तीन कर्णावती एक्सप्रेस",
        "rajdhani": "गाड़ी संख्या एक दो नौ पांच सात स्वर्ण जयंती राजधानी",
        "vande": "गाड़ी संख्या दो शून्य नौ शून्य एक वंदे भारत",
        "goods": "मालगाड़ी डब्ल्यू ए जी नौ",
        "sleeper": "गाड़ी संख्या एक दो नौ एक पांच आश्रम एक्सप्रेस",
        "shatabdi": "गाड़ी संख्या एक दो शून्य शून्य नौ शताब्दी एक्सप्रेस",
        "charter": "गाड़ी संख्या आठ दो नौ शून्य एक तेजस एक्सप्रेस",
        "gatimaan": "गाड़ी संख्या एक दो नौ शून्य एक गुजरात मेल",
        "superfast": "गाड़ी संख्या एक दो छह पांच पांच नवजीवन एक्सप्रेस",
        "duronto": "गाड़ी संख्या एक दो दो छह आठ दुरंतो एक्सप्रेस",
        "intercity": "गाड़ी संख्या दो दो नौ पांच नौ इंटरसिटी एक्सप्रेस",
        "memu_annd": "गाड़ी संख्या छह नौ एक एक छह आणंद मेमू",
        "memu_vg": "गाड़ी संख्या छह नौ एक आठ पांच विरमगाम मेमू",
        "memu_gnc": "गाड़ी संख्या छह नौ एक तीन एक गांधीनगर मेमू",
        "memu_cross": "गाड़ी संख्या छह नौ एक नौ एक आणंद गांधीनगर मेमू",
    },
    "en": {
        "local": "Train six nine one zero two Ahmedabad Vadodara MEMU",
        "express": "Train one two nine three three Karnavati Express",
        "rajdhani": "Train one two nine five seven Swarna Jayanti Rajdhani",
        "vande": "Train two zero nine zero one Vande Bharat",
        "goods": "Freight train W A G nine",
        "sleeper": "Train one two nine one five Ashram Express",
        "shatabdi": "Train one two zero zero nine Shatabdi Express",
        "charter": "Train eight two nine zero one Tejas Express",
        "gatimaan": "Train one two nine zero one Gujarat Mail",
        "superfast": "Train one two six five five Navjeevan Express",
        "duronto": "Train one two two six eight Duronto Express",
        "intercity": "Train two two nine five nine Intercity Express",
        "memu_annd": "Train six nine one one six Anand MEMU",
        "memu_vg": "Train six nine one eight five Viramgam MEMU",
        "memu_gnc": "Train six nine one three one Gandhinagar MEMU",
        "memu_cross": "Train six nine one nine one Anand Gandhinagar MEMU",
    },
}

INTROS = {
    "gu": "",
    "hi": "",
    "en": "",
}


def build_scripts():
    scripts = {}
    for lang in ("gu", "hi", "en"):
        items = {}
        # Train intro + number + name clips
        for kind, phrase in TRAINS[lang].items():
            items[f"train_{kind}"] = INTROS[lang] + phrase + ","

        # Stitchable tail phrases (concise so GU+HI+EN matches live train timing)
        if lang == "gu":
            items["delay"] = "મોડી ચાલી રહી છે."
            items["safety"] = "કૃપા કરી રેલવે પાટા ઓળંગશો નહીં. ફૂટ ઓવર બ્રિજનો ઉપયોગ કરો."
            for p in range(1, 9):
                n = GU_NUM[p]
                items[f"arr_p{p}"] = f"પ્લેટફોર્મ {n} પર આવી રહી છે."
                items[f"chg_p{p}"] = f"હવે પ્લેટફોર્મ {n} પર આવશે."
                items[f"ns_p{p}"] = f"પ્લેટફોર્મ {n} પરથી નોન-સ્ટોપ પસાર થઈ રહી છે. પીળી લાઇનથી દૂર રહો."
                items[f"dep_p{p}"] = f"પ્લેટફોર્મ {n} પરથી ઉપડવાની છે."
        elif lang == "hi":
            items["delay"] = "देरी से चल रही है।"
            items["safety"] = "कृपया ट्रैक पार न करें। फुट ओवर ब्रिज का उपयोग करें।"
            for p in range(1, 9):
                n = HI_NUM[p]
                items[f"arr_p{p}"] = f"प्लेटफ़ॉर्म {n} पर आ रही है।"
                items[f"chg_p{p}"] = f"अब प्लेटफ़ॉर्म {n} पर आएगी।"
                items[f"ns_p{p}"] = f"प्लेटफ़ॉर्म {n} से नॉन-स्टॉप गुज़र रही है। पीली रेखा से दूर रहें।"
                items[f"dep_p{p}"] = f"प्लेटफ़ॉर्म {n} से प्रस्थान करने वाली है।"
        else:
            items["delay"] = "is running late."
            items["safety"] = "Do not cross the tracks. Use the foot overbridge."
            for p in range(1, 9):
                n = EN_NUM[p]
                items[f"arr_p{p}"] = f"arriving on platform {n}."
                items[f"chg_p{p}"] = f"now on platform {n}."
                items[f"ns_p{p}"] = f"passing non-stop on platform {n}. Stand behind the yellow line."
                items[f"dep_p{p}"] = f"departing from platform {n}."
        scripts[lang] = items
    return scripts


async def synth_one(sem, tmp_dir, lang, key, text):
    out_path = OUT_ROOT / lang / f"{key}.ogg"
    async with sem:
        mp3_path = Path(tmp_dir) / f"{lang}_{key}.mp3"
        comm = edge_tts.Communicate(text, VOICES[lang], rate="+18%")
        await comm.save(str(mp3_path))
        subprocess.run(
            [
                "ffmpeg", "-y", "-loglevel", "error",
                "-i", str(mp3_path),
                "-af", PA_FILTER,
                "-ac", "1", "-ar", "24000",
                "-c:a", "libvorbis", "-q:a", "2",
                str(out_path),
            ],
            check=True,
        )
        if mp3_path.exists():
            os.remove(mp3_path)


async def main():
    scripts = build_scripts()
    sem = asyncio.Semaphore(6)
    with tempfile.TemporaryDirectory() as tmp_dir:
        tasks = []
        for lang, items in scripts.items():
            (OUT_ROOT / lang).mkdir(parents=True, exist_ok=True)
            for key, text in items.items():
                tasks.append(synth_one(sem, tmp_dir, lang, key, text))
        total = len(tasks)
        done = 0
        for coro in asyncio.as_completed(tasks):
            await coro
            done += 1
            if done % 20 == 0 or done == total:
                print(f"Generated {done}/{total} trilingual PA clips", flush=True)


if __name__ == "__main__":
    asyncio.run(main())
