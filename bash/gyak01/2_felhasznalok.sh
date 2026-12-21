#!/bin/bash
# 2_felhasznalok.sh - csoportok, felhasználók, jelszó, csoporttagság
# Linuxon a nevek kisbetűsek és ékezet nélküliek (a groupadd/useradd másképp hibát ad).

# ===== VÁLTOZÓK =====
CSOPORTOK='gazdasagi it termeles'
FELHASZNALOK='gazd1 gazd2 it1 term1 term2 term3 foni admin teszt'
JELSZO='Password123'                 # a feladat nem ad meg jelszót
# ====================

# 1) Csoportok
for cs in $CSOPORTOK; do
    groupadd "$cs"
done

# 2) Felhasználók: home mappa (-m), bash héj (-s), jelszó chpasswd-vel (a passwd visszakérdezne, ez nem)
#    Mindenki "sima felhasználó": nincs a sudo csoportban (mint Windowson a Users)
for f in $FELHASZNALOK; do
    useradd -m -s /bin/bash "$f"
    echo "$f:$JELSZO" | chpasswd
done

# 3) Mindenki a saját csoportjába (-M: a csoport teljes taglistája egy sorban, vesszővel)
gpasswd -M gazd1,gazd2       gazdasagi
gpasswd -M it1               it
gpasswd -M term1,term2,term3 termeles

# Ellenőrzés
for cs in $CSOPORTOK; do
    getent group "$cs"               # gazdasagi:x:1001:gazd1,gazd2
done
for f in $FELHASZNALOK; do
    id "$f"                          # uid=... groups=...
done
