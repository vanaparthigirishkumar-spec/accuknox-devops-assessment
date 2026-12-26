FROM ubuntu:24.04

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    cowsay \
    fortune-mod \
    fortunes-min \
    netcat-openbsd && \
    rm -rf /var/lib/apt/lists/*

ENV PATH="/usr/games:${PATH}"

RUN useradd --create-home --uid 10001 wisecow

WORKDIR /app

COPY wisecow.sh /app/wisecow.sh

RUN chmod +x /app/wisecow.sh && \
    chown wisecow:wisecow /app && \
    bash -n /app/wisecow.sh

USER wisecow

EXPOSE 4499

CMD ["bash", "/app/wisecow.sh"]