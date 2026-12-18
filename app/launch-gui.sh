#!/bin/bash
export DISPLAY=:1

if [ "$1" = "stop" ]; then
  pkill -f wsjtx || true
  pkill -f fldigi || true
  pkill -f flmsg || true
  exit 0
fi

sudo systemctl stop ardopcf direwolf

if [ "$1" = "wsjtx" ]; then
  pkill -f fldigi || true
  pkill -f flmsg || true
  nohup wsjtx >/dev/null 2>&1 &
elif [ "$1" = "fldigi" ]; then
  pkill -f wsjtx || true
  nohup fldigi >/dev/null 2>&1 &
  sleep 2
  nohup flmsg >/dev/null 2>&1 &
fi
