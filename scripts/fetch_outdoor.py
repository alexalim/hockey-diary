"""전국 17개 시도의 날씨(기상청 초단기예보)와 미세먼지(에어코리아 시도별 평균)를 받아 파일 하나로 만든다.

앱은 이 파일만 읽는다. 인증키는 여기(GitHub Actions)에만 있고 앱에는 들어가지 않는다.
받은 수치는 고치지 않는다(에어코리아는 변경 금지 조건). 좋음·나쁨 같은 말은 앱이 붙인다.
필요 환경변수: DATA_GO_KR_KEY(공공데이터포털 일반 인증키, Decoding). 로그에 키나 주소를 찍지 않는다.
사용: python3 scripts/fetch_outdoor.py out/v1.json
"""
import json
import math
import os
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

KST = timezone(timedelta(hours=9))
WEATHER = "https://apis.data.go.kr/1360000/VilageFcstInfoService_2.0/getUltraSrtFcst"
AIR = "https://apis.data.go.kr/B552584/ArpltnStatsSvc/getCtprvnMesureLIst"

# 시도 이름은 에어코리아 응답 칸 이름과 같다. 좌표는 날씨를 볼 대표 도시(시청·도청이 있는 곳).
REGIONS = {
    "seoul": (37.5665, 126.9780), "busan": (35.1796, 129.0756), "daegu": (35.8714, 128.6014),
    "incheon": (37.4563, 126.7052), "gwangju": (35.1595, 126.8526), "daejeon": (36.3504, 127.3845),
    "ulsan": (35.5384, 129.3114), "sejong": (36.4800, 127.2890), "gyeonggi": (37.2636, 127.0286),
    "gangwon": (37.8813, 127.7298), "chungbuk": (36.6424, 127.4890), "chungnam": (36.6588, 126.6728),
    "jeonbuk": (35.8242, 127.1480), "jeonnam": (34.8161, 126.4629), "gyeongbuk": (36.5684, 128.7294),
    "gyeongnam": (35.2280, 128.6811), "jeju": (33.4996, 126.5312),
}


def grid(lat, lon):
    """위도·경도 → 기상청 격자(5km, 람베르트 정각원추). 기상청이 공개한 변환식."""
    rad = math.pi / 180
    re = 6371.00877 / 5.0
    s1, s2, olon, olat = 30 * rad, 60 * rad, 126 * rad, 38 * rad

    def t(a):
        return math.tan(math.pi * 0.25 + a * 0.5)

    sn = math.log(math.cos(s1) / math.cos(s2)) / math.log(t(s2) / t(s1))
    sf = t(s1) ** sn * math.cos(s1) / sn
    ro = re * sf / t(olat) ** sn
    ra = re * sf / t(lat * rad) ** sn
    theta = (lon * rad - olon) * sn
    return int(ra * math.sin(theta) + 43 + 0.5), int(ro - ra * math.cos(theta) + 136 + 0.5)


def base_time(now):
    """초단기예보는 매시 30분 발표, 45분쯤부터 받을 수 있다."""
    b = now.astimezone(KST) - timedelta(minutes=45)
    return b.strftime("%Y%m%d"), b.strftime("%H") + "30"


def number(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None   # '-' 나 빈칸은 값 없음


def hours(items):
    """초단기예보 항목들을 시각별 한 줄로. 기온·하늘·강수가 다 있는 시각만 남긴다."""
    by = {}
    for it in items:
        at = datetime.strptime(it["fcstDate"] + it["fcstTime"], "%Y%m%d%H%M").replace(tzinfo=KST)
        by.setdefault(at, {})[it["category"]] = number(it["fcstValue"])
    out = []
    for at in sorted(by):
        v = by[at]
        if any(v.get(c) is None for c in ("T1H", "SKY", "PTY")):
            continue
        out.append({"at": at.isoformat(), "temp": v["T1H"], "sky": int(v["SKY"]), "rain": int(v["PTY"]), "wind": v.get("WSD")})
    return out


def air_time(text):
    """에어코리아는 자정을 '24:00'으로 적는다."""
    day, clock = text.split(" ")
    h, m = (int(x) for x in clock.split(":"))
    return datetime.strptime(day, "%Y-%m-%d").replace(tzinfo=KST) + timedelta(hours=h, minutes=m)


def latest(rows, region):
    """그 시도의 값이 있는 가장 최근 시각 하나. 없으면 (None, None)."""
    for r in sorted(rows, key=lambda r: air_time(r["dataTime"]), reverse=True):
        v = number(r.get(region))
        if v is not None:
            return int(v), air_time(r["dataTime"])
    return None, None


def build(weather, pm10, pm25, now):
    """weather: {시도: 예보 항목들}, pm10·pm25: 에어코리아 줄들 → 앱이 읽는 모양."""
    regions = {}
    for name in REGIONS:
        a, a_at = latest(pm10, name)
        b, b_at = latest(pm25, name)
        times = [t for t in (a_at, b_at) if t]
        regions[name] = {"hours": hours(weather.get(name, [])), "pm10": a, "pm25": b,
                         "airAt": min(times).isoformat() if times else None}
    return {"version": 1, "updatedAt": now.astimezone(KST).replace(microsecond=0).isoformat(), "regions": regions}


def call(url, params):
    """공공데이터포털은 자주 느리거나 끊겨 세 번까지 해 본다. 실패 이유에는 주소(키가 들어 있다)를 넣지 않는다."""
    full = url + "?" + urllib.parse.urlencode(params)
    reason = ""
    for i in range(3):
        try:
            with urllib.request.urlopen(full, timeout=20) as r:
                res = json.load(r)["response"]
            code = res["header"]["resultCode"]
            if code == "00":
                items = res["body"]["items"]
                return items["item"] if isinstance(items, dict) else items
            reason = f"resultCode {code}"
        except Exception as e:
            reason = type(e).__name__ + (f" {e.code}" if hasattr(e, "code") else "")
        if i < 2:
            time.sleep(3 * (i + 1))
    raise RuntimeError(reason)


def main():
    service = os.environ["DATA_GO_KR_KEY"].strip()
    now = datetime.now(KST)
    day, clock = base_time(now)
    weather, air = {}, {}
    for name, (lat, lon) in REGIONS.items():
        nx, ny = grid(lat, lon)
        try:
            weather[name] = call(WEATHER, {"serviceKey": service, "dataType": "JSON", "numOfRows": 100, "pageNo": 1,
                                           "base_date": day, "base_time": clock, "nx": nx, "ny": ny})
        except RuntimeError as e:
            print(f"날씨 {name}: {e}", file=sys.stderr)
    for item in ("PM10", "PM25"):
        try:
            # 일주일 치(168줄)를 다 받는다. 오래된 순으로 오면 첫 24줄이 지난주 값일 수 있다.
            air[item] = call(AIR, {"serviceKey": service, "returnType": "json", "numOfRows": 200, "pageNo": 1,
                                   "itemCode": item, "dataGubun": "HOUR", "searchCondition": "WEEK"})
        except RuntimeError as e:
            print(f"미세먼지 {item}: {e}", file=sys.stderr)
    print(f"날씨 {len(weather)}/{len(REGIONS)}곳 · 미세먼지 {len(air)}/2가지")
    # 한쪽이 통째로 비면 올리지 않는다. 앞서 올린 파일이 남고, 오래된 값은 앱이 알아서 안 쓴다.
    if not weather or len(air) < 2:
        sys.exit("값을 다 받지 못해 파일을 만들지 않는다")
    out = sys.argv[1]
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(build(weather, air["PM10"], air["PM25"], now), f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
