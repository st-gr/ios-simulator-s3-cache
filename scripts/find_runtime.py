#!/usr/bin/env python3
"""
Find iOS simulator runtime path by build version.
Reads simctl JSON from stdin and outputs the bundlePath or dataPath.
"""
import sys
import json

def main():
    if len(sys.argv) < 2:
        print("Usage: find_runtime.py <build_version>", file=sys.stderr)
        sys.exit(1)

    target_build = sys.argv[1]

    try:
        data = json.load(sys.stdin)
        for rt in data.get("runtimes", []):
            if rt.get("buildversion") == target_build:
                if rt.get("bundlePath"):
                    print(rt["bundlePath"])
                    sys.exit(0)
                if rt.get("dataPath"):
                    print(rt["dataPath"])
                    sys.exit(0)

        # Not found via buildversion, return nothing
        print(f"Build {target_build} not found in runtimes", file=sys.stderr)
    except Exception as e:
        print(f"Error parsing JSON: {e}", file=sys.stderr)

    sys.exit(1)

if __name__ == "__main__":
    main()
