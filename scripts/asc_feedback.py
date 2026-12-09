"""TestFlight 피드백(스크린샷+글, 충돌)을 App Store Connect API로 읽어 out/ 에 저장한다. 읽기 전용.

필요 환경변수: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH(.p8 경로). 로그에는 개수만 찍고 내용·메일은 찍지 않는다.
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.error
import urllib.request

import jwt  # pyjwt[crypto]

BUNDLE_ID = "com.aspynlim.hockeydiary"
API = "https://api.appstoreconnect.apple.com"
OUT = sys.argv[1] if len(sys.argv) > 1 else "out"


def token() -> str:
    key = open(os.environ["ASC_KEY_PATH"]).read()
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def get(path: str, params: dict | None = None) -> dict:
    url = path if path.startswith("http") else API + path
    if params:
        url += "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token()}"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        # 애플이 돌려준 오류 코드·설명만 찍는다(키·토큰은 찍지 않는다). 401만 보고는 키 폐기인지 약관인지 알 수 없었다(12-09).
        try:
            for err in json.load(e).get("errors", []):
                print(f"ASC {e.code}: {err.get('code')} — {err.get('title')} — {err.get('detail')}", file=sys.stderr)
        except Exception:
            print(f"ASC {e.code}: (본문 없음)", file=sys.stderr)
        raise


def all_pages(path: str, params: dict) -> tuple[list, list]:
    data, included, page = [], [], get(path, params)
    while True:
        data += page.get("data", [])
        included += page.get("included", [])
        nxt = page.get("links", {}).get("next")
        if not nxt or len(data) >= 200:
            return data, included
        page = get(nxt)


def main() -> None:
    os.makedirs(f"{OUT}/shots", exist_ok=True)
    apps = get("/v1/apps", {"filter[bundleId]": BUNDLE_ID})["data"]
    if not apps:
        sys.exit("앱을 찾지 못했다")
    app_id = apps[0]["id"]
    report = {}
    failed = False
    for kind in ["betaFeedbackScreenshotSubmissions", "betaFeedbackCrashSubmissions"]:
        try:
            data, included = all_pages(f"/v1/apps/{app_id}/{kind}", {"limit": 50, "sort": "-createdDate", "include": "build"})
        except urllib.error.HTTPError as e:
            print(f"{kind}: HTTP {e.code}")
            report[kind] = {"error": e.code}
            failed = True
            continue
        builds = {b["id"]: b["attributes"].get("version") for b in included if b["type"] == "builds"}
        items = []
        for d in data:
            a = d["attributes"]
            b = (d.get("relationships", {}).get("build", {}) or {}).get("data") or {}
            item = {"id": d["id"], "created": a.get("createdDate"), "build": builds.get(b.get("id")),
                    "comment": a.get("comment"), "device": a.get("deviceModel"), "os": a.get("osVersion"),
                    "shots": []}
            for i, s in enumerate(a.get("screenshots") or []):
                name = f"shots/{d['id']}_{i}.png"
                try:
                    urllib.request.urlretrieve(s["url"], f"{OUT}/{name}")
                    item["shots"].append(name)
                except Exception as e:  # 만료된 링크 등
                    item["shots"].append(f"download failed: {type(e).__name__}")
            items.append(item)
        report[kind] = items
        print(f"{kind}: {len(items)}건")
    json.dump(report, open(f"{OUT}/feedback.json", "w"), ensure_ascii=False, indent=2)
    if failed:
        # 결과 파일은 남기되 실행은 실패로. 인증 오류가 '피드백 0건'처럼 보이면 안 된다.
        sys.exit("App Store Connect API 오류가 있었다(위 HTTP 코드 확인)")


if __name__ == "__main__":
    main()
