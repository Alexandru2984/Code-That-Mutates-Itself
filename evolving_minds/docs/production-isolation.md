

## Production distribution cookie

Install `deploy/erlang-release-start` as root-owned `/usr/local/libexec/erlang-release-start` and `deploy/97-cookie-file.conf` in the systemd service drop-in directory. Keep the existing cookie in a root-owned 0600 file at `/etc/evolving-minds/credentials/erlang-cookie`; systemd loads it into the private runtime home. Coordinate cookie rotation separately.
