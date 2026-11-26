"""Kelime hata oranı (WER) ölçer. Kullanım: python3 -I score.py dogru.txt cikti.txt"""
import re
import sys

ONES = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
TENS = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]


def number_words(n: int) -> str:
    if n == 0:
        return "sıfır"
    words = []
    if n >= 1000:
        thousands, n = divmod(n, 1000)
        words += ([] if thousands == 1 else number_words(thousands).split()) + ["bin"]
    if n >= 100:
        hundreds, n = divmod(n, 100)
        words += ([] if hundreds == 1 else [ONES[hundreds]]) + ["yüz"]
    tens, ones = divmod(n, 10)
    words += [w for w in (TENS[tens], ONES[ones]) if w]
    return " ".join(words)


def normalize(text: str) -> list[str]:
    # WhisperKit çıktısındaki zaman damgası ve özel etiketleri at.
    text = re.sub(r"<\|[^|]*\|>", " ", text)
    text = re.sub(r"\[[^\]]*\]", " ", text)
    # "3'te" → "üçte": sayıya eklenen ek, okunuşuna bitişik yazılır.
    text = re.sub(r"(\d+)['’](\w+)", lambda m: number_words(int(m.group(1))) + m.group(2), text)
    text = re.sub(r"\d+", lambda m: " " + number_words(int(m.group())) + " ", text)
    text = text.replace("I", "ı").replace("İ", "i").lower()
    # Şapkalı harfler yazım tercihi; "hâlâ" ile "hala" aynı sayılır.
    text = text.replace("â", "a").replace("î", "i").replace("û", "u")
    text = re.sub(r"[^\w\s]", " ", text)
    return text.split()


def word_errors(ref: list[str], hyp: list[str]) -> tuple[int, list[tuple[str, str]]]:
    rows, cols = len(ref) + 1, len(hyp) + 1
    dist = [[0] * cols for _ in range(rows)]
    for i in range(rows):
        dist[i][0] = i
    for j in range(cols):
        dist[0][j] = j
    for i in range(1, rows):
        for j in range(1, cols):
            cost = 0 if ref[i - 1] == hyp[j - 1] else 1
            dist[i][j] = min(dist[i - 1][j] + 1, dist[i][j - 1] + 1, dist[i - 1][j - 1] + cost)
    # Hataları geri izle.
    i, j, diffs = len(ref), len(hyp), []
    while i > 0 or j > 0:
        if i > 0 and j > 0 and dist[i][j] == dist[i - 1][j - 1] + (ref[i - 1] != hyp[j - 1]):
            if ref[i - 1] != hyp[j - 1]:
                diffs.append((ref[i - 1], hyp[j - 1]))
            i, j = i - 1, j - 1
        elif i > 0 and dist[i][j] == dist[i - 1][j] + 1:
            diffs.append((ref[i - 1], "∅"))
            i -= 1
        else:
            diffs.append(("∅", hyp[j - 1]))
            j -= 1
    return dist[-1][-1], list(reversed(diffs))


if __name__ == "__main__":
    ref = normalize(open(sys.argv[1], encoding="utf-8").read())
    hyp = normalize(open(sys.argv[2], encoding="utf-8").read())
    errors, diffs = word_errors(ref, hyp)
    print(f"WER {100 * errors / len(ref):.1f}%  ({errors} hata / {len(ref)} kelime)")
    for expected, got in diffs:
        print(f"   beklenen: {expected:<16} çıkan: {got}")
