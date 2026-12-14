# Benchmarks

```sh
shards install
./run.sh                         # requests per second, needs wrk
crystal run --release alloc.cr   # bytes allocated per request, in process
```

`run.sh` takes options via environment: `THREADS` (4), `CONNECTIONS` (64), `DURATION` (10s) and
`SERVERS` ("stdlib radbas kemal grip").

## Results

Requests per second with `wrk -t4 -c64 -d10s`, everything on one machine (Apple M5, 10 cores), Crystal 1.22.3,
single-threaded servers built with `--release`. Runs vary by about 5%:

| server | /plaintext | /json | /users/42 | /chain |
|---|---:|---:|---:|---:|
| stdlib `HTTP::Server`, hand-written dispatch | 161570 | 155048 | 160716 | 159883 |
| radbas-framework | 162359 | 154936 | 159152 | 163147 |
| Kemal 1.15.0 | 154334 | 151257 | 151143 | 158600 |
| Grip 5.1.1 | 161211 | 152263 | 161428 | 161100 |

`/chain` passes 5 middleware that do nothing. Grip runs its 5 pipes one after another before the endpoint
instead of nesting them.
