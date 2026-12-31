# py-nvtool.py

`py-nvtool.py` is a **modified** copy of [Akisoft41/py-nvtool](https://github.com/Akisoft41/py-nvtool) v0.2.0 (GPL-3.0-or-later). It embeds NVIDIA's pynvml bindings (BSD-3-Clause, © NVIDIA Corporation, see the header of the file). It is not covered by the RigControl license, it stays under its own licenses and belongs to its authors.

install this copy ( the default for RigControl workers ):

```
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool && sudo chmod +x /usr/sbin/py-nvtool
```

## what is modified

one change, in `set1()`: the order the settings of one call are applied in. it is the same order as `rigtune`:

| step | set ( one call with locks and / or offsets ) | reset ( a call with `--setcore 0` and `--setmem 0` ) |
|---|---|---|
| 1 | core offset to 0, if one is on ( only when a lock changes ) | core offset to 0 |
| 2 | lock the core | mem offset to 0 |
| 3 | mem offset to 0 if one is on, then change the mem lock | unlock mem |
| 4 | the new mem offset, if given | unlock the core |
| 5 | the core offset last ( the old one is put back when none was given and the core stays locked ) | |

`--reset` ( added in this copy ) is `--setcore 0 --setmem 0 --setcoreoffset 0 --setmemoffset 0 --setpl 0`, a setting given with its own value is kept ( `--reset --setpl 250` ), fans are left alone ( add `--setfan 0` ). an older py-nvtool ignores an unknown option and then does nothing, so scripts that must work with any version keep one call per setting.

power limit and fan are applied first, as upstream. one second is waited between two steps that were really made ( same as rigtune ), so a clock has moved before the next change. upstream order: power limit, fan, locked core clock, locked mem clock, core offset, mem offset.

why: unlocking the memory clock, or changing its lock, changes the GPU's power profile ( performance state ), and a core clock that is not locked with a high core offset on can crash the GPU ( it then needs a reset ). so the core offset is brought to 0 before the clocks change and raised last, with the clocks already locked. to get this order give all settings in ONE call ( the dashboard's apply script does, `py-nvtool --setmem .. --setmemoffset .. --setcore .. --setcoreoffset ..` ); separate calls are applied in the order they are run. a reset script can use one call ( `py-nvtool -i <id> --setcoreoffset 0 --setmemoffset 0 --setmem 0 --setcore 0` ). not tested on a GPU yet.

## upstream

the original release, if you want it instead ( it has the old order ): https://github.com/Akisoft41/py-nvtool/releases ( v0.2.0 ).
