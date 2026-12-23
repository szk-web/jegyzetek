#!/bin/bash
# 3_felhasznalok.sh - SZERVER: SULI (az OU helyett csoport), IGAZGATO, DIAK1, DIAK2, TANAR, DIAKOK csoport (3.1 a-b)
# Linuxon nincs szervezeti egység (OU) - helyette egy suli csoport, amelynek mindenki tagja.

# ===== VÁLTOZÓK =====
JELSZO='Password123'
FELHASZNALOK='igazgato diak1 diak2 tanar'
# ====================

groupadd -f suli
groupadd -f diakok
for f in $FELHASZNALOK; do
    id "$f" >/dev/null 2>&1 || useradd -m -s /bin/bash "$f"
    echo "$f:$JELSZO" | chpasswd
    usermod -aG suli "$f"
done
gpasswd -M diak1,diak2 diakok

# Ellenőrzés
getent group suli diakok             # suli:...:igazgato,diak1,diak2,tanar · diakok:...:diak1,diak2
for f in $FELHASZNALOK; do id "$f"; done
