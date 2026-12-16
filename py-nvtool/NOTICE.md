# py-nvtool.py

`py-nvtool.py` is a **modified** copy of [Akisoft41/py-nvtool](https://github.com/Akisoft41/py-nvtool) v0.2.0 (GPL-3.0-or-later). It embeds NVIDIA's pynvml bindings (BSD-3-Clause, © NVIDIA Corporation, see the header of the file). It is not covered by the RigControl license, it stays under its own licenses and belongs to its authors.

install this copy ( the default for RigControl workers ):

```
sudo curl -fsSL https://raw.githubusercontent.com/greenfirn/RigControl-public/main/py-nvtool/py-nvtool.py -o /usr/sbin/py-nvtool && sudo chmod +x /usr/sbin/py-nvtool
```

## what is modified

one change, in `set1()`: the order the settings of one call are applied in.

* upstream: power limit, fan, locked core clock, locked mem clock, core offset, mem offset
* this copy, when the call has `--setcore 0` or `--setmem 0` ( a reset of the locked clocks ): power limit, fan, **core offset, mem offset**, then the locked clock resets
* this copy, any other call ( locking a clock to a value, only offsets ): the upstream order

why: unlocking the memory clock changes the GPU's power profile ( performance state ). when the clocks were unlocked first and the offsets reset last, the GPU ran the new profile with the old, possibly very high, core offset still on, which could end with the GPU needing a reset. lowering the offsets first means the profile changes at the new offset. a reset call should include the offset ( `--setcoreoffset 0` ), a reset without it still unlocks with whatever offset is on. not tested on a GPU yet.

## upstream

the original release, if you want it instead ( it has the old order ): https://github.com/Akisoft41/py-nvtool/releases ( v0.2.0 ).
