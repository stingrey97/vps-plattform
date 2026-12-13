#!/usr/bin/env bash
#
# Legt bei AWS das Ziel für das nächtliche Backup an. Einmalig, in der AWS CloudShell:
#   1. In der AWS-Konsole die CloudShell öffnen (Symbol ">_" in der oberen Leiste).
#   2. Dort über "Aktionen" > "Datei hochladen" diese Datei hochladen.
#   3. Ausführen mit: bash aws-backup-einrichten.sh <region>
#      Die Region muss eine sein, die das Konto erlaubt, bei einem AWS-Projekt die ihm zugewiesene,
#      für Deutschland eu-north-1 (Stockholm). Sie gehört danach als backup_s3_region ins Inventar.
#
# Angelegt werden:
#   - ein S3-Bucket in der genannten Region, nicht öffentlich, mit Versionierung
#   - ein Benutzer "vps-backup", dessen Schlüssel nur diesen Bucket erreicht
#
# Der Schlüssel des Servers kann Dateien anlegen, lesen und löschen, aber keine älteren Versionen
# entfernen. Wer den Server übernimmt, kann die Backups deshalb nicht endgültig löschen: Gelöschte
# oder überschriebene Dateien bleiben 30 Tage als ältere Version erhalten.
#
# Am Ende stehen drei Werte auf dem Bildschirm. Sie werden auf dem Mac mit
# scripts/backup-zugang-eintragen.sh verschlüsselt ins Repository eingetragen.

set -euo pipefail

REGION=${1:?Aufruf: bash aws-backup-einrichten.sh <region>, zum Beispiel eu-north-1}
BUCKET="vps-backup-$(openssl rand -hex 6)"
BENUTZER=vps-backup

echo "Bucket $BUCKET in $REGION anlegen"
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
  --create-bucket-configuration "LocationConstraint=$REGION" >/dev/null
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
aws s3api put-bucket-lifecycle-configuration --bucket "$BUCKET" --lifecycle-configuration '{
  "Rules": [{
    "ID": "alte-versionen-nach-30-tagen-entfernen",
    "Status": "Enabled",
    "Filter": {},
    "NoncurrentVersionExpiration": {"NoncurrentDays": 30},
    "Expiration": {"ExpiredObjectDeleteMarker": true},
    "AbortIncompleteMultipartUpload": {"DaysAfterInitiation": 7}
  }]
}'

echo "Benutzer $BENUTZER anlegen"
aws iam create-user --user-name "$BENUTZER" >/dev/null
aws iam put-user-policy --user-name "$BENUTZER" --policy-name nur-backup-bucket --policy-document '{
  "Version": "2012-10-17",
  "Statement": [
    {"Effect": "Allow",
     "Action": ["s3:ListBucket", "s3:GetBucketLocation"],
     "Resource": "arn:aws:s3:::'"$BUCKET"'"},
    {"Effect": "Allow",
     "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
     "Resource": "arn:aws:s3:::'"$BUCKET"'/*"}
  ]
}'
read -r SCHLUESSEL_ID SCHLUESSEL < <(aws iam create-access-key --user-name "$BENUTZER" \
  --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)

cat <<AUSGABE

Fertig. Diese drei Werte auf dem Mac mit scripts/backup-zugang-eintragen.sh eintragen:

  Bucket:             $BUCKET
  Access Key ID:      $SCHLUESSEL_ID
  Secret Access Key:  $SCHLUESSEL

Der Secret Access Key wird nur dieses eine Mal angezeigt.
AUSGABE
