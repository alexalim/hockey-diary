"""테스트 계층: Unit + Contract — 받은 값을 앱이 읽는 모양으로 바꾸는 부분. 네트워크는 쓰지 않는다.

만든 결과가 Swift 시험이 읽는 예시 파일(outdoor_v1.json)과 같아야 한다. 한쪽만 바꾸면 여기서 깨진다.
실행: python3 scripts/test_fetch_outdoor.py   (예시 파일을 새로 쓰려면 --write)
"""
import json
import os
import sys
import unittest
from datetime import datetime

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fetch_outdoor as f  # noqa: E402

FIXTURE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../HockeyCore/Tests/HockeyCoreTests/outdoor_v1.json")


def forecast(clock, temp, sky, rain, wind="2.1"):
    values = {"T1H": temp, "SKY": sky, "PTY": rain, "WSD": wind, "LGT": "0"}
    return [{"fcstDate": "20261216", "fcstTime": clock, "category": c, "fcstValue": v} for c, v in values.items()]


def sample():
    rows10 = [{"dataTime": "2026-12-16 13:00", "seoul": "28", "busan": "95", "jeju": "-"},
              {"dataTime": "2026-12-16 14:00", "seoul": "30", "busan": "96", "jeju": ""}]
    rows25 = [{"dataTime": "2026-12-16 14:00", "seoul": "12", "busan": "41", "jeju": None}]
    weather = {"seoul": forecast("1400", "6", "1", "0") + forecast("1500", "5", "1", "0"),
               "busan": forecast("1400", "11", "3", "0"),
               "jeju": forecast("1400", "9", "4", "1")}
    return f.build(weather, rows10, rows25, datetime(2026, 12, 16, 14, 20, tzinfo=f.KST))


class Outdoor(unittest.TestCase):
    def test_grid_matches_published_points(self):
        self.assertEqual(f.grid(37.5665, 126.9780), (60, 127))   # 서울
        self.assertEqual(f.grid(35.1796, 129.0756), (98, 76))    # 부산

    def test_base_time_waits_until_published_and_crosses_midnight(self):
        self.assertEqual(f.base_time(datetime(2026, 12, 16, 14, 20, tzinfo=f.KST)), ("20261216", "1330"))
        self.assertEqual(f.base_time(datetime(2026, 12, 16, 14, 50, tzinfo=f.KST)), ("20261216", "1430"))
        self.assertEqual(f.base_time(datetime(2026, 12, 16, 0, 20, tzinfo=f.KST)), ("20261215", "2330"))

    def test_air_time_reads_24_as_next_midnight(self):
        self.assertEqual(f.air_time("2026-12-16 24:00"), datetime(2026, 12, 17, 0, 0, tzinfo=f.KST))

    def test_latest_value_unchanged_and_blank_is_none(self):
        r = sample()["regions"]
        self.assertEqual((r["seoul"]["pm10"], r["seoul"]["pm25"]), (30, 12))
        self.assertIsNone(r["jeju"]["pm10"])
        self.assertEqual(len(r), 17)

    def test_incomplete_hour_is_dropped(self):
        self.assertEqual(f.hours([{"fcstDate": "20261216", "fcstTime": "1400", "category": "T1H", "fcstValue": "5"}]), [])

    def test_matches_fixture_the_app_reads(self):
        with open(FIXTURE, encoding="utf-8") as fp:
            self.assertEqual(sample(), json.load(fp))


if __name__ == "__main__":
    if "--write" in sys.argv:
        with open(FIXTURE, "w", encoding="utf-8") as fp:
            json.dump(sample(), fp, ensure_ascii=False, indent=1)
    else:
        unittest.main()
