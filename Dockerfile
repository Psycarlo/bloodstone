# Bloodstone in a container. Nothing of the settings or the data is in the image: settings come
# from the environment, and the data belongs into a volume at /data.

FROM ubuntu:24.04 AS build
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates clang curl git libsecp256k1-dev lld \
    && rm -rf /var/lib/apt/lists/*

# The sums are here and not fetched, so that a release that is replaced later isn't taken. For
# another version, take them from its SHA256SUMS.txt.
ARG BLOOD_VERSION=0.0.26
ARG BLOOD_SHA256_AMD64=48d8559540831112ae35d5699db990eec5176566eee8e3ac29505fd34e62c1e6
ARG BLOOD_SHA256_ARM64=5dfb7513c951b806aa32caf6c2bfedefd07e509571634624f5f27062ad219870
RUN case "$(dpkg --print-architecture)" in \
        amd64) name="blood-$BLOOD_VERSION-linux-x86_64" sum="$BLOOD_SHA256_AMD64" ;; \
        arm64) name="blood-$BLOOD_VERSION-linux-arm64" sum="$BLOOD_SHA256_ARM64" ;; \
        *) echo "there is no Blood for this processor" >&2; exit 1 ;; \
    esac \
    && curl -fsSL -o /tmp/blood.tar.gz "https://github.com/anomalyco/blood/releases/download/v$BLOOD_VERSION/$name.tar.gz" \
    && echo "$sum  /tmp/blood.tar.gz" | sha256sum -c - \
    && mkdir /opt/blood \
    && tar -xzf /tmp/blood.tar.gz -C /opt/blood \
    && rm /tmp/blood.tar.gz

WORKDIR /src
COPY package.blood package.lock ./
COPY src ./src
# In one step, since Blood's cache doesn't work across the layers of an image.
RUN /opt/blood/blood pkg fetch && /opt/blood/blood build --release -o /bloodstone


FROM ubuntu:24.04
# curl is for the health check.
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl libsecp256k1-1 \
    && rm -rf /var/lib/apt/lists/* \
    && userdel --remove ubuntu \
    && useradd --uid 1000 --user-group --no-create-home --shell /usr/sbin/nologin bloodstone \
    && install -d -o bloodstone -g bloodstone -m 700 /data /backup
COPY --from=build /bloodstone /usr/local/bin/bloodstone

# A new volume takes over the owner of the directory, so the relay can write to it. /backup is for
# exports, which can't be next to the data.
USER bloodstone
ENV BLOODSTONE_DIR=/data
VOLUME /data
EXPOSE 3355

HEALTHCHECK --interval=30s --timeout=5s --start-period=60s \
    CMD curl -fsS "http://127.0.0.1:${RELAY_PORT:-3355}/health" || exit 1

ENTRYPOINT ["bloodstone"]
