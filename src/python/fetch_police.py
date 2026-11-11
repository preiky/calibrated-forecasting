"""Download the authors' public police-study CSV to a local directory."""

import argparse
import hashlib
from pathlib import Path
from urllib.error import URLError
from urllib.request import Request, urlopen

SOURCE_URL = "https://files.osf.io/v1/resources/wrbg5/providers/osfstorage/69a864b56fb4930e24797b88"
SOURCE_SHA256 = "ff15ceabf17b55f3c26894d4fe024c41200ac3cceda33c08c610fd48786bd6d6"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="Local destination directory")
    args = parser.parse_args()

    request = Request(SOURCE_URL, headers={"User-Agent": "Calibrated forecasting guide"})
    try:
        with urlopen(request, timeout=45) as response:
            payload = response.read(1_000_001)
    except (URLError, TimeoutError) as error:
        parser.exit(1, f"Could not download the OSF file: {error}\n")
    if hashlib.sha256(payload).hexdigest() != SOURCE_SHA256:
        parser.exit(1, "The download does not match the source version used in the guide.\n")
    args.directory.mkdir(parents=True, exist_ok=True)
    destination = args.directory / "Merged_ForPublic.csv"
    with destination.open("xb") as output:
        output.write(payload)
    print(destination)


if __name__ == "__main__":
    main()
