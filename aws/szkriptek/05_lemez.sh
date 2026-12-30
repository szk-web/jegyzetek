#!/bin/bash
# 05_lemez.sh - AWS: lemez (EBS) egy géphez: létrehozás, csatolás, növelés, pillanatkép, visszaállítás. Újra is futtatható.
# ===== VÁLTOZÓK =====
REGIO='us-east-1'                     # melyik régióban
GEP='web1'                            # melyik géphez - a gép neve
LEMEZ='adat'                          # a lemez neve; ha még nincs, létrehozza
MERET_GB='10'                         # mérete GB-ban; ha a lemez már megvan és kisebb, ekkorára növeli
#KEPBOL='adat'                        # ha az új lemez egy másik lemez legutóbbi pillanatképéből készüljön - annak a lemeznek a neve
#MAPPA='/adat'                        # ha a gépen belül is használatba kell venni: formázás, csatolás - mappa
#PILLANATKEP='igen'                   # ha pillanatkép (snapshot) is kell róla
# ===== PARANCSOK - nem kell átírni =====
# [-] A kimenet ne álljon meg lapozni
export AWS_PAGER='' AWS_REGION="$REGIO" AWS_DEFAULT_REGION="$REGIO"
# [-] A gép és a zónája (a lemeznek ugyanabban a zónában kell lennie)
read -r I ZONA IP FH <<< "$(aws ec2 describe-instances --filters "Name=tag:Name,Values=$GEP" Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].[InstanceId,Placement.AvailabilityZone,PublicIpAddress,Tags[?Key=='Belepes']|[0].Value]" --output text)"
[ "${I:-None}" = None ] && { echo "NEM FUT ILYEN GÉP: $GEP"; exit 1; }
# [-] A lemez: ha már van, azt használja
V=$(aws ec2 describe-volumes --filters "Name=tag:Name,Values=$LEMEZ" "Name=availability-zone,Values=$ZONA" --query 'Volumes[0].VolumeId' --output text)
if [ "$V" = None ]; then
    OPC=(--size "$MERET_GB")
    # [KEPBOL] A legutóbbi pillanatképből
    if [ -n "$KEPBOL" ]; then
        S=$(aws ec2 describe-snapshots --owner-ids self --filters "Name=tag:Lemez,Values=$KEPBOL" Name=status,Values=completed --query 'sort_by(Snapshots,&StartTime)[-1].SnapshotId' --output text)
        [ "$S" = None ] && { echo "NINCS PILLANATKÉP: $KEPBOL"; exit 1; }
        OPC+=(--snapshot-id "$S"); echo "Pillanatképből: $S"
    fi
    V=$(aws ec2 create-volume "${OPC[@]}" --availability-zone "$ZONA" --volume-type gp3 --tag-specifications "ResourceType=volume,Tags=[{Key=Name,Value=$LEMEZ}]" --query VolumeId --output text)
    aws ec2 wait volume-available --volume-ids "$V"
fi
# [-] Növelés, ha a kért méret nagyobb
MOST=$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].Size' --output text)
if [ "$MERET_GB" -gt "$MOST" ]; then
    aws ec2 modify-volume --volume-id "$V" --size "$MERET_GB" >/dev/null && echo "Növelés: $MOST GB -> $MERET_GB GB"
    for k in $(seq 60); do
        a=$(aws ec2 describe-volumes-modifications --volume-ids "$V" --query 'VolumesModifications[0].ModificationState' --output text)
        case $a in optimizing|completed) break;; esac; sleep 5
    done
fi
# [-] Csatolás az első szabad eszköznévre
if [ "$(aws ec2 describe-volumes --volume-ids "$V" --query 'Volumes[0].State' --output text)" = available ]; then
    FOGLALT=$(aws ec2 describe-instances --instance-ids "$I" --query 'Reservations[0].Instances[0].BlockDeviceMappings[].DeviceName' --output text)
    for b in f g h i j k l m n o p; do [[ $FOGLALT == */dev/sd$b* ]] || break; done
    aws ec2 attach-volume --volume-id "$V" --instance-id "$I" --device "/dev/sd$b" >/dev/null
    aws ec2 wait volume-in-use --volume-ids "$V"
fi
# [MAPPA] A gépen belül: formázás (csak ha üres), csatolás, fstab, a fájlrendszer megnövelése
if [ -n "$MAPPA" ]; then
    ssh -i ~/vizsga-kulcs.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "${FH/None/ec2-user}@$IP" 'sudo bash -s' <<VEGE2
D=/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${V/-/}
for i in \$(seq 30); do [ -e \$D ] && break; sleep 2; done
blkid \$D >/dev/null || mkfs.ext4 -q -L "$LEMEZ" \$D
# pillanatképből készült lemez: ugyanaz az azonosítója (UUID), mint az eredetinek - ha az is ezen a gépen van, kap egy újat
U=\$(blkid -c /dev/null -s UUID -o value \$D)
if [ \$(blkid -c /dev/null -t UUID="\$U" -o device | wc -l) -gt 1 ] && ! findmnt -n "\$(readlink -f \$D)" >/dev/null; then
    e2fsck -fy \$D >/dev/null 2>&1; tune2fs -U random -L "$LEMEZ" \$D >/dev/null
    U=\$(blkid -c /dev/null -s UUID -o value \$D)
fi
mkdir -p "$MAPPA"
grep -q "\$U" /etc/fstab || echo "UUID=\$U $MAPPA ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload; mount -a; resize2fs \$D 2>/dev/null
df -h "$MAPPA"; ls -la "$MAPPA"
VEGE2
fi
# [PILLANATKEP] Pillanatkép dátummal
if [ -n "$PILLANATKEP" ]; then
    S=$(aws ec2 create-snapshot --volume-id "$V" --description "$LEMEZ $(date +%Y-%m-%d_%H%M)" --tag-specifications "ResourceType=snapshot,Tags=[{Key=Name,Value=$LEMEZ-$(date +%Y%m%d-%H%M)},{Key=Lemez,Value=$LEMEZ}]" --query SnapshotId --output text)
    echo "Pillanatkép: $S (várok, míg elkészül)"; aws ec2 wait snapshot-completed --snapshot-ids "$S"
fi
# [-] Ellenőrzés
echo '== ELLENŐRZÉS =='
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$I" --query "Volumes[].{Nev:Tags[?Key=='Name']|[0].Value,Azonosito:VolumeId,GB:Size,Allapot:State,Eszkoz:Attachments[0].Device}" --output table
aws ec2 describe-snapshots --owner-ids self --query "sort_by(Snapshots,&StartTime)[].{Azonosito:SnapshotId,Lemez:Tags[?Key=='Lemez']|[0].Value,GB:VolumeSize,Mikor:StartTime,Allapot:State}" --output table
