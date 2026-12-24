"""words.txt + a word-pair count file -> app/LocalWhisperKeyboard/bigrams.bin
Usage: python3 make_bigrams.py frequency_bigramdictionary_en_243_342.txt   (from the symspellpy package, MIT)
Layout: UInt32 word count, UInt32 offsets[count+1], UInt16 next word index[n], UInt8 -ln(P)*20[n]; next words sorted."""
import sys, math, struct, pathlib, array
K = pathlib.Path(__file__).resolve().parent/'app/LocalWhisperKeyboard'
words = K.joinpath('words.txt').read_text().split('\n'); words = [w for w in words if w]
idx = {w: i for i, w in enumerate(words)}
rows = {}; total = {}
for line in open(sys.argv[1], encoding='utf-8-sig'):
    p = line.split()
    if len(p) != 3: continue
    a, b, n = p[0], p[1], int(p[2])
    total[a] = total.get(a, 0) + n
    if a in idx and b in idx: rows.setdefault(idx[a], []).append((idx[b], n))
off = [0]; nxt = array.array('H'); cost = bytearray()
for i, w in enumerate(words):
    for j, n in sorted(rows.get(i, [])):
        nxt.append(j); cost.append(min(255, round(-math.log(n/total[w])*20)))
    off.append(len(nxt))
K.joinpath('bigrams.bin').write_bytes(struct.pack('<I', len(words)) + struct.pack(f'<{len(off)}I', *off) + nxt.tobytes() + bytes(cost))
print(len(words), len(nxt))
