"""Serial, deterministic manufacturing entry point. Run from any directory."""
import os
from argparse import ArgumentParser

# Keep one build well below the desktop's shared workstation load budget.
for key in ("OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "OMP_NUM_THREADS"):
    os.environ[key] = "1"


def build():
    import fabricate
    import shelters
    import geology
    import towers
    import weather

    fabricate.GAME.mkdir(exist_ok=True, parents=True)
    fabricate.load_cad()
    for ice in (False, True):
        shelters.build_shelter(ice).export()
        geology.build_caps(ice).export()
        towers.build_tower(ice).export()
    geology.build_tunnel().export()
    towers.build_station().export()
    towers.build_azimuth().export()
    weather.finish_map()


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="read existing GLBs only")
    if not parser.parse_args().check:
        build()
    from verify import verify
    verify()
