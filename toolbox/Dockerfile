# Convoy toolbox image (milestone M1, see ROADMAP.md and toolbox/README.md).
# Real POSIX utilities, a real init so signals reach the process (ADR 0008),
# artifact helpers that hash and meter (ADR 0001, cost story), and the annotation database.

# trixie: its dash accepts `sh -o pipefail`, which every compiled stage uses (docs/pipeline-compiler.md §9.1).
FROM debian:trixie-slim

ARG TOOLBOX_VERSION=0.1.0
LABEL org.opencontainers.image.title="convoy-toolbox" \
      org.opencontainers.image.version="${TOOLBOX_VERSION}" \
      org.opencontainers.image.source="https://github.com/marcioyoshida/Convoy-Fleet-Manager"

# GNU coreutils, findutils, diffutils, grep, sed, gawk; tini as init
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      coreutils findutils diffutils grep sed gawk bsdextrautils \
      tini ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# Collation and locale are pinned: sort on node A must merge with sort on node B.
ENV LC_ALL=C LANG=C

# The annotation database ships with the image and is versioned with it.
COPY annotations.yaml /etc/convoy/annotations.yaml

# Artifact helpers and merge programs (toolbox/README.md). Still to come in M1:
#   convoy-merge-sum (wc), convoy-merge-renumber (nl), inlined small outputs.
COPY bin/ /usr/local/bin/
# The M1 exit test runs against the installed image: sh /usr/local/lib/convoy/test/m1-exit.sh
COPY test/ /usr/local/lib/convoy/test/

# A real init: tini reaps and forwards signals to the child, so TERM/HUP/USR1 reach the process.
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["sh"]
