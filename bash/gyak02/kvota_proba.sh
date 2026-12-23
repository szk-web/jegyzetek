#!/bin/bash
# kvota_proba.sh - 11. pont: tanar1 és diak1 nevében ír az I-re: 6 MB sikerül, utána 5 MB már nem (11 MB > 10 MB)
for u in tanar1 diak1; do
    echo "== $u =="
    sudo -u $u dd if=/dev/zero of=/mnt/I/Kvotateszt/${u}_6mb.bin bs=1M count=6 status=none && echo '6 MB: OK'
    sudo -u $u dd if=/dev/zero of=/mnt/I/Kvotateszt/${u}_5mb.bin bs=1M count=5 status=none && echo '5 MB: OK' || echo '5 MB: NEM ENGEDI (kvóta)'
done
repquota -v -s /mnt/I 2>&1 | grep -v 'device tmpfs'
