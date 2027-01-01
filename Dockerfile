# Containerized, headless VICE, suitable for ripping SID register dumps, etc.
#
# $ docker build -f Dockerfile . -t anarkiwi/headlessvice
#
# One SID:
#
# $ docker run --rm -v /scratch/hvsc:/scratch/hvsc -t anarkiwi/headlessvice /usr/local/bin/vsiddump.py --dumpdir=/scratch/hvsc/ --songlengths=/scratch/hvsc/C64Music/DOCUMENTS/Songlengths.md5 --sid /scratch/hvsc/C64Music/MUSICIANS/H/Hubbard_Rob/Commando.sid
#
# Multiple directories:
#
# $ for d in /scratch/hvsc/C64Music/MUSICIANS/G/Goto80 /scratch/hvsc/C64Music/MUSICIANS/0-9/4-Mat /scratch/hvsc/C64Music/MUSICIANS/H/Hubbard_Rob ; do ddir=$(basename $d) ; mkdir /scratch/preframr/dumps/$ddir ; find $d -name \*sid -print |parallel --jobs 64 --progress docker run --rm -v /scratch/hvsc:/scratch/hvsc -v /scratch/preframr/dumps:/scratch/preframr/dumps -t anarkiwi/headlessvice /usr/local/bin/vsiddump.py --dumpdir=/scratch/preframr/dumps/$ddir --songlengths=/scratch/hvsc/C64Music/DOCUMENTS/Songlengths.md5 --sid ; done
#
# Entire HVSC:
#
# find /scratch/hvsc -name \*sid -print |parallel --jobs 8 --progress docker run --rm -v /scratch/hvsc:/scratch/hvsc -t anarkiwi/headlessvice /usr/local/bin/vsiddump.py --songlengths=/scratch/hvsc/C64Music/DOCUMENTS/Songlengths.md5 --sid

# Updated by .github/workflows/upstream-bump.yml.
ARG ASID_VICE_REF=v3.11.0.0

FROM ubuntu:26.04 AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    autoconf automake bison build-essential ca-certificates dos2unix file flex \
    git libcurl4-openssl-dev pkg-config texinfo xa65 zlib1g-dev

WORKDIR /vice/asid-vice
ARG ASID_VICE_REF
RUN git init && \
    git fetch --depth=1 https://github.com/anarkiwi/asid-vice.git "refs/tags/${ASID_VICE_REF}" && \
    git checkout --detach FETCH_HEAD && \
    git submodule update --init --recursive --depth=1 && \
    tools/prepare-vice.sh

WORKDIR /vice/asid-vice/.cache/vice
# The VSID bus trace hook requires CPU history.
RUN ./autogen.sh && \
    ./configure --disable-arch --enable-headlessui --enable-cpuhistory \
        --disable-html-docs --without-pulse --without-alsa --without-png \
        --disable-dependency-tracking --disable-realdevice --disable-rs232 --disable-ipv6
RUN make -C src/monitor mon_parse.h mon_parse.c mon_lex.c && \
    make -j"$(nproc)" all && make install

FROM ubuntu:26.04
RUN apt-get update && apt-get install -yq libcurl4 libgomp1 zlib1g python3 python3-pip python3-psutil python3-pandas python3-pytest && apt -y autoremove && apt-get clean && pip install --break-system-packages pyarrow "retrochipmap>=0.1.0"
COPY --from=builder /usr/local /usr/local
COPY vsiddump.py /usr/local/bin/vsiddump.py
COPY test_vsiddump.py /usr/local/bin/test_vsiddump.py

RUN cd /usr/local/bin && python3 -m pytest test_vsiddump.py -v && rm test_vsiddump.py
RUN mkdir -p "$HOME/.local/state/vice" && \
    help=$(vsid -help 2>&1) && printf '%s\n' "$help" | grep -F -- -bustrace
RUN /usr/local/bin/vsiddump.py --dump /tmp/test.zst --help
