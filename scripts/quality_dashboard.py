#!/usr/bin/env python3
"""Quality Dashboard - Real-time metrics"""
import subprocess
import time
from datetime import datetime


def get_score():
    result = subprocess.run(
        "pylint src/runners/pool_runner.py --score=yes 2>&1 | grep 'rated at' | awk '{print $7}' | cut -d'/' -f1",
        shell=True,
        capture_output=True,
        text=True,
    )
    try:
        return float(result.stdout.strip())
    except:
        return 0.0


while True:
    print("\033[2J\033[H")  # Clear screen
    print("=" * 80)
    print("QUALITY DASHBOARD")
    print("=" * 80)
    print(f"Time: {datetime.now().strftime('%H:%M:%S')}\n")

    score = get_score()
    print(f"Quality: {score:.2f}/10.00")

    # Progress bar
    filled = int(50 * score / 10)
    bar = "█" * filled + "░" * (50 - filled)
    print(f"[{bar}] {score/10*100:.1f}%\n")

    if score >= 9.5:
        print("Status: ✅ EXCELLENT - 95th percentile!")
    elif score >= 8.0:
        print("Status: 🟢 GOOD")
    elif score >= 7.0:
        print("Status: 🟡 ACCEPTABLE")
    else:
        print("Status: 🔴 NEEDS WORK")

    print(f"\nTarget: 9.50/10")
    print(f"Gap:    +{9.5-score:.2f} points\n")
    print("Press Ctrl+C to exit")

    try:
        time.sleep(10)
    except KeyboardInterrupt:
        print("\n\nDashboard closed")
        break
