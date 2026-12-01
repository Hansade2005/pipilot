# PiPilot HyperFrames render template — renders the SAME HTML composition the editor previews
# (HyperFrames, Apache-2.0, github.com/heygen-com/hyperframes) to MP4, so export == preview.
# Alias: pipilot-hyperframes   Resources: 8 vCPU / 8192 MB (set at build time by the workflow).
#
# Separate from pipilot-video on purpose: that template's build deletes it first, and HyperFrames
# needs Node >= 22.19 while the storyboard engine there is on Node 20.
FROM node:22-slim

ENV DEBIAN_FRONTEND=noninteractive
# ffmpeg/ffprobe (encode + audio mix) + chrome-headless-shell's system libraries + real fonts.
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl ffmpeg \
    fonts-liberation fonts-dejavu-core fonts-noto-core fonts-noto-color-emoji \
    libnss3 libnspr4 libatk1.0-0 libatk-bridge2.0-0 libcups2 libdrm2 libxkbcommon0 libatspi2.0-0 \
    libxcomposite1 libxdamage1 libxfixes3 libxrandr2 libgbm1 libpango-1.0-0 libcairo2 libasound2 \
    libglib2.0-0 libdbus-1-3 libx11-6 libx11-xcb1 libxcb1 libxext6 libxrender1 libxshmfence1 \
    && rm -rf /var/lib/apt/lists/*

# The CLI, pinned, installed once (no npx download at render time).
WORKDIR /opt/hyperframes
RUN npm init -y >/dev/null 2>&1 && npm install --omit=dev hyperframes@0.10.4

# The headless Chrome HyperFrames drives, at a FIXED path (E2B commands don't reliably inherit
# image ENV, so the render command passes HYPERFRAMES_BROWSER_PATH explicitly).
RUN npx --yes @puppeteer/browsers install chrome-headless-shell@158.0.8127.88 --path /opt/chrome \
    && ln -sf "$(find /opt/chrome -type f -name chrome-headless-shell | head -1)" /usr/local/bin/chrome-headless-shell \
    && /usr/local/bin/chrome-headless-shell --version

# Same output dir as pipilot-video so the API's download server + render_poll work unchanged.
RUN mkdir -p /opt/pipilot-video/out /home/user/hf && chmod -R a+rwX /opt/pipilot-video /opt/hyperframes /opt/chrome

# Warm-up render at build time: proves the toolchain and primes caches.
RUN printf '%s' '<!doctype html><html><head><meta charset="UTF-8"/><style>html,body{margin:0}#root{position:relative;width:320px;height:180px;background:#123}</style></head><body><div id="root" data-composition-id="main" data-start="0" data-duration="1" data-width="320" data-height="180" data-no-timeline></div></body></html>' > /tmp/warm.html \
    && mkdir -p /tmp/warm && mv /tmp/warm.html /tmp/warm/index.html \
    && cd /tmp/warm && HYPERFRAMES_NO_TELEMETRY=1 HYPERFRAMES_NO_UPDATE_CHECK=1 HYPERFRAMES_BROWSER_PATH=/usr/local/bin/chrome-headless-shell /opt/hyperframes/node_modules/.bin/hyperframes render --output /tmp/warm/out.mp4 --quality draft \
    && ls -la /tmp/warm/out.mp4 && rm -rf /tmp/warm

RUN (id -u user >/dev/null 2>&1 || useradd -m -s /bin/bash user)
RUN chmod -R a+rwX /home/user && chown -R user:user /home/user
USER user
WORKDIR /home/user
ENV HYPERFRAMES_BROWSER_PATH=/usr/local/bin/chrome-headless-shell
ENV HYPERFRAMES_NO_TELEMETRY=1
ENV HYPERFRAMES_NO_UPDATE_CHECK=1
CMD ["/bin/bash"]
