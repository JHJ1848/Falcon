"""Edit the Python station tables and regenerate the ship with native CAD tools."""
from argparse import ArgumentParser
from pathlib import Path
import numpy as np

from yard import ROOT, OUT, compile_parts, unpack
import hull, island, machinery, vehicles


def verify():
    pieces = {**unpack(OUT / "Tideway.glb"), **unpack(OUT / "FlightSystems.glb")}

    def extent(name):
        points = pieces[name][0]
        return points.min(axis=0), points.max(axis=0)

    floor, roof = extent("Deck")
    assert np.allclose(floor, [-27, -.43, -150]) and np.allclose(roof, [55, 0, 162])
    assert extent("Keel")[0][1] <= -29 and extent("Keel")[1][1] >= -17.52 - 1e-5
    assert extent("Island")[1][1] > 44
    assert extent("Lift")[0][0] + 56.92 > 48
    assert extent("Deflector")[1][2] + 124.20 < 128.72
    assert extent("Deflector")[1][0] < 7.47
    assert extent("Carriage")[1][1] < .11
    pins = pieces["Bridle"][0]
    assert max(abs(pins[:,0])) < .06
    assert np.allclose(pins.max(axis=0)[1:] - .036, [.298 - .070, .280 - .124])
    assert all(abs(extent(k)[1][1]-1.) < .01 for k in ("Ram","Jack","Wire"))

    # Check the running surface for clearances on the actual exported triangles.
    # The narrow guide gap is centered under the double wheel. It may not open
    # under the tyres. Heights are measured only on upward-facing triangles.
    tris = [pieces[n][0][pieces[n][2]] for n in ("Deck", "Rails")]
    facets = np.concatenate(tris)
    u, v = facets[:,1] - facets[:,0], facets[:,2] - facets[:,0]
    up = np.cross(u, v)[:,1]
    faces = facets[up > 1.e-7]
    for x in [-15., -2.22, -.137, .137, 2.22, 15.]:
        z = np.arange(-149.9, 121.98, .2)
        top = np.full(len(z), -100.)
        for a,b,c in faces:
            if not min(a[0],b[0],c[0]) <= x <= max(a[0],b[0],c[0]):
                continue
            u, v = b-a, c-a
            det = u[0]*v[2]-v[0]*u[2]
            s = ((x-a[0])*v[2]-(z-a[2])*v[0])/det
            t = ((z-a[2])*u[0]-(x-a[0])*u[2])/det
            valid = (s>=-1.e-6) & (t>=-1.e-6) & (s+t<=1.000001)
            top = np.maximum(top, np.where(valid, a[1]+u[1]*s+v[1]*t, -100.))
        assert top.min() >= -.02 and top.max() <= .035, (x, z[top.argmin()], top.min(), top.max())
    print(f"Passed {len(pieces)} groups, 6 longitudinal deck traces and launch mechanism clearances.")


def main():
    args = ArgumentParser(description=__doc__)
    mode = args.add_mutually_exclusive_group()
    mode.add_argument("--cad", type=Path, help="write a fresh set of Bob and Forma programs to DIR")
    mode.add_argument("--from-cad", nargs="?", type=Path, const=ROOT/"native", metavar="DIR",
                      help="pack edited native CAD programs instead of generating parts")
    args.add_argument("--only", choices=("models","maps","check"), help="default builds all")
    opts = args.parse_args()
    if opts.only in (None, "models"):
        compile_parts("Tideway", [hull.hull(),hull.flight_deck(),hull.ribbing(),
            hull.bays(),island.command(),island.antennae()], opts.cad, opts.from_cad)
        compile_parts("FlightSystems", [machinery.launch_system(),machinery.sensors(),
            machinery.service(),machinery.landing_lights(),vehicles.tractor(),vehicles.rescue()],
            opts.cad, opts.from_cad)
    if opts.only in (None, "maps"):
        from textures import prepare
        prepare()
    if opts.only != "maps":
        verify()


if __name__ == "__main__":
    main()
