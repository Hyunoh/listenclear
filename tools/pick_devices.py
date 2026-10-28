#!/usr/bin/env python3
"""devicectl 목록(JSON)에서 설치 대상 iPhone·Apple Watch를 고른다 (tools/setup-mac.sh 전용).

기본 출력: <iPhone udid> <iPhone 이름> <Watch udid> <Watch 이름>  (없으면 '-', 이름의 공백은 '_')
--list:    한 줄에 한 대씩 "<iOS|watchOS> <udid> <이름> <connected|disconnected|…>"
           연결된 기기만 내보내고, 연결된 기기가 하나도 없는 종류는 그 종류를 모두 내보낸다
           (Watch는 설치할 수 있어도 disconnected로 보일 때가 있다).
           (본인·아내 기기처럼 여러 대일 때 setup-mac.sh가 고르거나 모두 설치하는 데 쓴다)
"""
import json, sys

devices = json.load(open(sys.argv[1])).get("result", {}).get("devices", [])
RANK = {"connected": 0, "disconnected": 1}


def state(d):
    return d.get("connectionProperties", {}).get("tunnelState") or "unknown"


def candidates(platform):
    cands = [d for d in devices if d.get("hardwareProperties", {}).get("platform") == platform]
    cands.sort(key=lambda d: RANK.get(state(d), 2))
    return cands


def describe(d):
    udid = d.get("hardwareProperties", {}).get("udid") or d.get("identifier") or "-"
    name = (d.get("deviceProperties", {}).get("name") or "-").replace(" ", "_")
    return udid, name


if "--list" in sys.argv[2:]:
    for platform in ("iOS", "watchOS"):
        cands = candidates(platform)
        connected = [d for d in cands if state(d) == "connected"]
        for d in connected or cands:
            udid, name = describe(d)
            print(platform, udid, name, state(d))
else:
    def pick(platform):
        cands = candidates(platform)
        return describe(cands[0]) if cands else ("-", "-")
    i = pick("iOS"); w = pick("watchOS")
    print(i[0], i[1], w[0], w[1])
