# Z-Core Caches

## Overview

Z-Core has two caches. A lookup takes one cycle, so the pipeline does not wait on memory when the data is already there.

The instruction cache is 32 KiB and two-way. Lines are 16 bytes. A miss fills the whole line with one burst. A small prefetcher can ask for the next line at the same time.

The data cache is the same size and shape. It is write-back and write-allocate, and it chooses the victim with one LRU bit per set. A dirty victim goes into an 8-entry write buffer. Each entry holds one line and later writes it back as one burst.

A normal load or store miss does not stop the pipeline. It joins a four-entry miss buffer (the MSHR). Several loads to the same line share one entry, and that entry has its own bus read. A store writes its bytes into the entry and finishes. Instructions that need a register still waiting on a load are held by a scoreboard. Set `MSHR_EN` to 0 if you want the old behaviour, where a miss blocks until the line arrives.

`INST_CACHE_DEPTH` and `DATA_CACHE_DEPTH` are the number of words in one way. The default is 4096, which is 1024 sets of four words.

## Instruction cache

| | |
|---|---|
| Organization | 2-way |
| Size | 32 KiB |
| Line | 16 bytes, one burst |
| Lookup | 1 cycle |

A miss requests the line on bus ID 1. Words are sent to the fetch buffer as they arrive. The line can be hit only after the last word is written. An uncached fetch is a single read and is not stored in the cache.

`FENCE.I` walks every set and marks it invalid. The same walk runs after reset.

## Next-line prefetch

When fetch uses line L, or misses on L, the prefetcher looks up line L+1. If that line is missing and the address is executable, it requests the line on bus ID 2. Only one prefetch waits at a time. A demand fetch has priority. A prefetch can still be on the bus together with a demand fill and with data fills. Set `IPREFETCH_EN` to 0 to turn this off.

## Data cache

| | |
|---|---|
| Organization | 2-way, LRU |
| Size | 32 KiB |
| Line | 16 bytes |
| Policy | write-back, write-allocate |

A hit returns the word on the next cycle. A miss sends a dirty victim to the write buffer and refills the line. If the missing line is still in the write buffer, it is copied back into the cache and is not read from memory again.

A store that misses merges its bytes into the line when the line is installed. With the MSHR enabled, that store leaves the memory stage and the pipeline continues.

After reset, a walker clears the tags and the pipeline waits until it is done. On the FPGA, `FENCE.I` uses a second walk that writes every dirty line back.

## Write buffer

There are eight entries. If a line is written back again while it is still buffered, that entry is updated in place. The buffer does not use a second slot for the same line. A load that misses in the cache and hits in the buffer receives the whole line.

## Deferred misses

There are four line entries. They use bus read IDs 4, 5, 6 and 7. Loads to a line that is already being fetched share that entry. They write their registers when the line arrives, one load per cycle, in any order.

A store to a line already in flight writes its bytes into the entry and retires. It waits only when an older load of that same line has not finished. Otherwise the load could see the newer store.

Atomics, uncached accesses, CSR instructions, fences and traps wait until every miss has finished.

## Bus

Fills and write-backs are bursts of four words. Uncached accesses and MMIO are single transfers. Peripherals stay on AXI4-Lite. One slave can have up to four reads in flight, or up to four writes, but not both at once. A write-buffer drain may start the next burst before the previous write response comes back. An uncached store waits for its own response.

The signal list is in [AXI_INTERFACE.md](AXI_INTERFACE.md).

## Counters

`icache-misses` counts a retired instruction in the cycle its requested word arrives. Prefetches are not counted.

`dcache-misses` counts each cached load or store that misses. A miss served from the write buffer counts too. If several loads join a fill that is already on the bus, each of them counts as a miss.

Counters 13 to 31 are read-only. They show how full the MSHR is, why a request waited, and how many reads and writes are on the bus. On Linux, `perf stat --mem` prints them.

| n | Linux event | What it counts |
|---|---|---|
| 13 | `mshr-load-occupancy` | loads waiting in the MSHR |
| 14 | `mshr-full-stalls` | cycles spent waiting for a free entry or load slot |
| 15 | `mshr-line-occupancy` | line entries in use |
| 16 | `mshr-filled` | lines that have arrived and wait to be installed |
| 17 | `mshr-store-waits` | a store waiting behind an older load of its line |
| 18 | `mshr-wb-waits` | a line read held back by the write buffer |
| 19 | `mshr-bus-waits` | a line read the bus did not accept |
| 20/21 | `bus-lfb-inflight` / `-requests` | MSHR line reads on the bus, and how many were issued |
| 22/23 | `bus-ifetch-inflight` / `-requests` | instruction reads, including prefetches and uncached fetches |
| 24/25 | `bus-dread-inflight` / `-requests` | single data reads (blocking refill or uncached load) |
| 26/27 | `bus-write-inflight` / `-requests` | writes, from the address beat until the response |
| 28 | `bus-ar-stalls` | cycles with a read address waiting to be accepted |
| 29 | `bus-single-waits` | a single-transfer request waiting on the bus |
| 30 | `sdram-full-waits` | a CPU request waiting because the SDRAM queue is full |
| 31 | `sdram-lcd-waits` | a CPU request waiting while the LCD DMA holds the SDRAM |

Counters 30 and 31 are driven by the FPGA SDRAM logic. The simulation top ties them to zero.
