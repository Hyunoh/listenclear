#!/usr/bin/env python3
"""devicectl 목록(JSON)에서 설치 대상 iPhone·Apple Watch를 고른다 (tools/setup-mac.sh 전용).
출력: <iPhone udid> <iPhone 이름> <Watch udid> <Watch 이름>  (없으면 '-', 이름의 공백은 '_')
"""
import json, sys
devices = json.load(open(sys.argv[1])).get("result", {}).get("devices", [])
def pick(platform):
    cands = [d for d in devices if d.get("hardwareProperties", {}).get("platform") == platform]
    rank = {"connected": 0, "disconnected": 1}
    cands.sort(key=lambda d: rank.get(d.get("connectionProperties", {}).get("tunnelState"), 2))
    if not cands: return ("-", "-")
    d = cands[0]
    udid = d.get("hardwareProperties", {}).get("udid") or d.get("identifier") or "-"
    name = (d.get("deviceProperties", {}).get("name") or "-").replace(" ", "_")
    return (udid, name)
i = pick("iOS"); w = pick("watchOS")
print(i[0], i[1], w[0], w[1])
