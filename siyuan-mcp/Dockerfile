# siyuan-mcp — MCP server for SiYuan Note
# Source: https://github.com/PurpleLiu/siyuan-mcp
# The upstream repo has no Dockerfile; build from a pinned source commit.
FROM node:22-alpine AS build
ARG SIYUAN_MCP_COMMIT=9cea97b2f73e1421446eb1295a0095643f7f0e27
WORKDIR /app
RUN wget -qO /tmp/siyuan-mcp.tar.gz \
      "https://github.com/PurpleLiu/siyuan-mcp/archive/${SIYUAN_MCP_COMMIT}.tar.gz" \
 && tar -xzf /tmp/siyuan-mcp.tar.gz --strip-components=1 -C /app \
 && rm /tmp/siyuan-mcp.tar.gz
# Patch upstream http.ts to create one MCP server/transport per session.
# Upstream reuses a single transport, so later sessions fail with
# "Server already initialized" after the first session closes.
COPY http.ts /app/mcp-server/bin/http.ts
RUN npm ci && npm run build

FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY --from=build /app/package.json /app/package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force
COPY --from=build /app/dist ./dist
EXPOSE 3000
ENTRYPOINT ["node", "dist/mcp-server/bin/http.js"]
CMD ["--port", "3000"]
