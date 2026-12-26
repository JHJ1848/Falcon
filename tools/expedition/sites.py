"""Regenerate Falcon's six locations and three mission props, serially."""
import sys
sys.dont_write_bytecode = True

import foundry
import alpine
import basin
import coast


def main():
    foundry.stock()
    for assembly in (coast.platform,coast.receiver,coast.raft,
                     basin.field,basin.depot,basin.cargo,
                     alpine.gallery,alpine.summit,alpine.balloon):
        assembly().write()


if __name__=="__main__":
    main()
