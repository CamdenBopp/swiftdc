#!/bin/zsh
# Usage: guard.sh <outdir> <kill-MB> -- command...
# Runs the command with stdout/stderr in <outdir>, logs its memory FOOTPRINT
# (not RSS: compressed pages leave RSS but count against the host) every
# second to <outdir>/mem.log, and kills it past <kill-MB>. Follows the real
# child when the command is a wrapper such as /usr/bin/time. Never globs.
out=$1; snap=999999; limit=$2; shift 3
mkdir -p "$out"
: > "$out/mem.log"
start=$(date +%s)
"$@" > "$out/stdout" 2> "$out/stderr" &
P=$!
snapped=0
blind=0
while kill -0 $P 2>/dev/null; do
  C=$(pgrep -P $P | head -1); W=${C:-$P}
  fp=
  if [[ $blind == 0 ]]; then
    # `footprint` asks the system for the other process's task, and that
    # request can block for good (2026-12-28: behind an authorization
    # dialog nobody answered, every guard hung for two hours after its
    # command had exited). Give it three seconds, once.
    footprint -p $W > "$out/.footprint" 2>/dev/null &
    F=$!
    for tick in 1 2 3 4 5 6; do kill -0 $F 2>/dev/null || break; sleep 0.5; done
    if kill -0 $F 2>/dev/null; then
      kill $F 2>/dev/null
      blind=1
      echo "footprint does not answer on this host: guarding on RSS from here, which misses compressed pages" >> "$out/mem.log"
    else
      fp=$(awk '{for(i=1;i<NF;i++) if($i=="Footprint:"){v=$(i+1);u=$(i+2); if(u=="GB")v*=1024; else if(u=="KB")v/=1024; else if(u=="B")v=0; print int(v); exit}}' "$out/.footprint")
    fi
    wait $F 2>/dev/null
  fi
  if [[ $blind == 1 ]]; then
    rss=$(ps -o rss= -p $W 2>/dev/null)
    [[ -n $rss ]] && fp=$(( rss / 1024 ))
  fi
  t=$(( $(date +%s) - start ))
  echo "$t ${fp:-?}" >> "$out/mem.log"
  if [[ -n $fp && $fp -gt $snap && $snapped == 0 ]]; then
    snapped=1
    echo "snapshot at ${fp}MB t=$t" >> "$out/mem.log"
    heap -s $P > "$out/heap.txt" 2>&1
    sample $P 5 -file "$out/sample.txt" > /dev/null 2>&1
  fi
  if [[ -n $fp && $fp -gt $limit ]]; then
    kill $W $P
    echo "KILLED at ${fp}MB t=$t" >> "$out/mem.log"
    break
  fi
  sleep 1
done
wait $P
rc=$?
echo "exit $rc after $(( $(date +%s) - start ))s" >> "$out/mem.log"
exit $rc
