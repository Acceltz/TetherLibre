#!/bin/bash
# Corre la batería de pruebas del motor con una versión: bateria.sh <carpeta-version> <carpeta-salida>
VER=$1; OUT=$2
export PATH=/home/claude/herr/pwsh:$PATH
mkdir -p $OUT; rm -f $OUT/*.txt
ln -sfn $VER /home/claude/kit/TetherLibre
rm -rf /home/claude/prueba/datos /home/claude/prueba/pd /home/claude/prueba/pd? /home/claude/prueba/pd?? /tmp/raizT /tmp/raizM /tmp/c?.json
mkdir -p /home/claude/prueba/raiz
cp $VER/prueba/fakeadb*.sh /home/claude/prueba/; chmod +x /home/claude/prueba/*.sh $VER/prueba/fakeadb*.sh
export TEMP=/tmp
cd /tmp
python3 $VER/prueba/clash_falso.py > /tmp/clash.port & PC=$!
python3 $VER/prueba/celular_falso.py > /tmp/cel.port & PL=$!
python3 $VER/prueba/logs_srv.py > /dev/null 2>&1 & PS=$!
sleep 2
CLASH=$(head -1 /tmp/clash.port); CEL=$(head -1 /tmp/cel.port)
for f in $VER/prueba/*.ps1; do
  n=$(basename $f .ps1)
  case $n in an_ejemplo) continue;; esac
  args=""
  case $n in medidor_t) args="-puertoApi $CLASH";; puente_t) args="-puertoCel $CEL";; arreglos_*) args="-Codigo $VER";; esac
  # Desde 10t los datos van en la raíz, que varias pruebas comparten: cada una sigue viendo solo los de su ProgramData.
  pd=$(grep -om1 'ProgramData = "[^"]*"' $f | sed 's#.*/##; s/"//'); pd=/home/claude/prueba/datos/${pd:-$n}; mkdir -p $pd
  for r in /home/claude/prueba/raiz /home/claude/prueba/off/raiz; do mkdir -p $r; rm -rf $r/datos-programa; ln -s $pd $r/datos-programa; done
  if [ $n = pings_hist_t ]; then
    timeout 300 pwsh -NoProfile -File $f -fase 1 > $OUT/$n.txt 2>&1; echo "--- fase 2" >> $OUT/$n.txt
    timeout 300 pwsh -NoProfile -File $f -fase 2 >> $OUT/$n.txt 2>&1
  else
    timeout 300 pwsh -NoProfile -File $f $args > $OUT/$n.txt 2>&1
  fi
  echo "$n salida=$?" >> $OUT/_codigos.txt
done
for c in /tmp/c1.json /tmp/c2.json /tmp/c3.json /tmp/c4.json; do [ -f $c ] && cp $c $OUT/cfg_$(basename $c); done
kill $PC $PL $PS 2>/dev/null
echo TERMINADO >> $OUT/_codigos.txt
