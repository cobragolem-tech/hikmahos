#!/usr/bin/env python3
import os, re, sys

src_nf = sys.argv[1]
dst_nf = sys.argv[2]

with open(src_nf, "r", encoding="utf-8", errors="replace") as f:
    s = f.read()

hikmah_case = r'''
        "Hikmah"*|"hikmah"*)
            set_colors 6 4 7
            read -rd '' ascii_data <<'EOF'
${c1}       _____         _____
${c1}      /#####\       /#####\
${c1}      |#####|       |#####|
${c1}      |#####|       |#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|   ${c3}*${c1}   |#####|
${c1}      |#####|  ${c3}/#${c1}   |#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|${c2}=======${c1}|#####|
${c1}      |#####|       |#####|
${c1}      |#####|       |#####|
${c1}      \#####/       \#####/
${c2}       H I K M A H   O S 2
EOF
        ;;

'''

if '"Hikmah"*|"hikmah"*)' not in s:
    # Insert right before the "Debian"*) branch inside get_distro_ascii()
    m = re.search(r'^([ \t]*"Debian"\*\))', s, re.M)
    assert m, "Could not locate Debian ASCII block in neofetch!"
    s = s[:m.start()] + hikmah_case + s[m.start():]
    print("[PATCH] Injected native 'Hikmah' ASCII logo block into neofetch!")
else:
    print("[INFO] neofetch already contains native Hikmah ASCII logo.")

os.makedirs(os.path.dirname(dst_nf), exist_ok=True)
with open(dst_nf, "w", encoding="utf-8") as f:
    f.write(s)
os.chmod(dst_nf, 0o755)
