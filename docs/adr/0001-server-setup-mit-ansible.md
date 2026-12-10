# 0001: Server-Setup als Code mit Ansible

Status: angenommen (10.12.2026)

## Kontext

Der alte Server wurde von Hand eingerichtet. Niemand konnte mehr sagen, welche Einstellung warum
gesetzt war, und ein Neuaufbau hätte Raten bedeutet. Der neue Server soll sich jederzeit aus dem
Repository neu aufbauen lassen.

## Entscheidung

Das gesamte Setup des Servers liegt als Ansible-Playbook im Ordner `ansible/`. Am Server wird
nichts von Hand geändert. Wer etwas ändern will, ändert das Playbook und lässt es laufen.

Betrachtete Alternativen:

- **Shell-Skript:** schnell geschrieben, aber nicht wiederholbar. Ein zweiter Lauf muss denselben
  Zustand ergeben, und das kostet in Shell viel Handarbeit.
- **cloud-init:** läuft nur beim ersten Start und eignet sich nicht für spätere Änderungen.

## Folgen

- Ein Neuaufbau ist ein Befehl vom Mac aus. Auf dem Server muss dafür nichts installiert sein.
- Jede Änderung am Server ist im Verlauf des Repositorys nachvollziehbar.
- Die Playbooks werden vor dem Einsatz gegen eine lokale Debian-VM getestet.
- Ansible ist ein weiteres Werkzeug, das auf dem Mac installiert und gepflegt werden muss.
