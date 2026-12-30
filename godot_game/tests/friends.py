#!/usr/bin/env python3
"""Races several copies of the game against each other over a real connection and compares what they saw.

tests/friends.py                          with a stand-in for Supabase Realtime
tests/friends.py launch1.json launch2...  with launches from a real server; prints the results as JSON
"""
import json, os, pathlib, subprocess, sys, tempfile

GAME = pathlib.Path(__file__).resolve().parent.parent
GODOT = os.environ.get("GODOT", str(GAME.parent / "tools/godot"))
LENGTH = 1955.487


def start(*args):
    return subprocess.Popen([GODOT, "--headless", "--path", str(GAME), "--script", *map(str, args)],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)


def race(launches, plans, timeout):
    runs = [start("res://tests/friend.gd", "--", path, 0.94 - 0.03 * i, plans.get(i, ""))
            for i, path in enumerate(launches)]
    logs = []
    for run in runs:
        out, _ = run.communicate(timeout=timeout)
        assert "SCRIPT ERROR" not in out, out[:3000]
        logs.append(out)
    seen = []
    for log in logs:
        one = {"at": {}, "end": None}
        for line in log.splitlines():
            parts = line.split(" ", 2)
            if len(parts) < 2: continue
            if parts[1] == "GO": one["go"] = float(parts[0]) - float(parts[2])
            if parts[1] == "AT":
                _, slot, s, side, here = parts[2].split()
                one["at"].setdefault(int(slot), []).append((float(parts[0]), float(s), float(side), here))
            if parts[1] == "END": one["end"] = json.loads(parts[2])
        seen.append(one)
    return seen, logs


def gap(a, b):
    return abs((a - b + LENGTH / 2) % LENGTH - LENGTH / 2)


def errors(seen, driver, watcher):
    """How far from its real place `watcher` saw `driver`'s car, in metres, over the race."""
    truth, out = seen[driver]["at"][driver], []
    for t, s, side, here in seen[watcher]["at"][driver]:
        for (t0, s0, *_), (t1, s1, *_) in zip(truth, truth[1:]):
            if t0 <= t <= t1 and t1 - t0 < 1 and here == "here":
                out.append((t, gap(s, s0 + ((s1 - s0) % LENGTH) * (t - t0) / (t1 - t0))))
    return out


def report(seen):
    starts = [one["go"] for one in seen]
    print("clocks agree within %.0f ms" % (1000 * (max(starts) - min(starts))))
    assert max(starts) - min(starts) < 0.25, starts
    for d in range(len(seen)):
        for w in range(len(seen)):
            if d != w and seen[d]["at"]:
                off = sorted(e for _, e in errors(seen, d, w))
                print("player %d as seen by %d: off by %.1f m in the middle case, %.1f m at worst 5%%" % (d, w, off[len(off) // 2], off[int(len(off) * .95)]))
                assert off[len(off) // 2] < 3, "cars are out of step"


def main():
    if len(sys.argv) > 1:
        seen, _ = race(sys.argv[1:], {}, 400)
        report(seen)
        print(json.dumps([one["end"] for one in seen]))
        return
    port = 40000 + os.getpid() % 20000
    relay = start("res://tests/relay.gd", "--", port)
    try:
        with tempfile.TemporaryDirectory() as folder:
            def launches(room, count):
                car = {"paintHex": "#D7263D", "topSpeedKph": 215, "accelerationMps2": 6, "brakingMps2": 9.5, "gripG": 1}
                players = [{"slot": i, "username": f"racer_{i}", "car": car} for i in range(count)]
                for i in range(count):
                    path = pathlib.Path(folder, f"{room}{i}.json")
                    path.write_text(json.dumps({"protocol": 1, "sessionId": f"s{i}", "laps": 1, "checkpointsPerLap": 8, "car": car,
                        "racerName": f"racer_{i}", "online": {"lobbyId": room, "url": f"http://127.0.0.1:{port}", "key": "k", "token": "t", "slot": i, "players": players}}))
                    yield path
            # One loads late, one loses the connection for six seconds, one leaves in the middle.
            seen, logs = race(list(launches("a", 4)), {1: "drop", 2: "late", 3: "quit"}, 200)
            report(seen)
            ends = [one["end"] for one in seen]
            assert ends[3] is None and all(ends[:3]), ends
            order = sorted(range(3), key=lambda i: ends[i]["splits"][-1])
            for place, i in enumerate(order):
                assert ends[i]["place"] == place + 1, ("everyone agrees on the places", ends)
                assert ends[i]["fireworks"] == (place == 0), "fireworks at the finish for the winner only"
                assert ends[i]["party"], "everyone sees the fireworks of the ceremony"
                assert ends[i]["podium"] == order, ("everyone sees the same podium", ends[i]["podium"], order)
            for i in range(3):
                assert seen[i]["at"][3][-1][3] == "gone", "a player who left disappears"
                assert len(ends[i]["splits"]) == 8 and ends[i]["splits"] == sorted(ends[i]["splits"])
            print("FRIENDS TEST PASSED", [(e["place"], e["splits"][-1]) for e in ends[:3]])
    finally:
        relay.kill()


main()
