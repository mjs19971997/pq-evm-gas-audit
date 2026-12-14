import sys, re
import fitz  # PyMuPDF
doc = fitz.open(sys.argv[1])
print(f"pages: {doc.page_count}")
full = []
for i in range(doc.page_count):
    t = doc.load_page(i).get_text()
    full.append(t)
txt = "\n".join(full)
print(f"characters extracted: {len(txt)}")
out = sys.argv[2]
open(out, 'w', encoding='utf-8', newline='\n').write(txt)
print(f"written: {out}")
print()
for needle in ["SLH-DSA-SHA2-128-24", "128-24", "3856", "3,856", "2^24", "2 24",
               "not approved for general-purpose use", "SLHsig", "Moody", "Dang",
               "10.6028", "h =", "d =", "lg w"]:
    n = txt.count(needle)
    print(f"  {needle!r:48} -> {n} occurrence(s)")
