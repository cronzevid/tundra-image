# tundra-image

Container image of [Tundra](https://github.com/alesha-pro/Tundra), whose author publishes none.
`Dockerfile` is the author's `packaging/docker/Dockerfile` unchanged (MIT, see LICENSE): a CUDA 12.8 runtime with
the release archive `TUNDRA_VERSION` from alesha-pro/Tundra, checked against the release's SHA256SUMS.

Push a tag named after the release, without the "v", to build and publish it:

```sh
git tag 0.3.1 && git push origin 0.3.1   # -> ghcr.io/cronzevid/tundra-image:0.3.1
```

Used by the llama-cpp chart in conf_k8s (`tundraImage`): the server runs `serve --config /config/<profile>.json`,
an init container writes that file with `python3 /opt/tundra/configs/prepare.py <profile>`.
