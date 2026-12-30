#!/usr/bin/env node
/**
 * SiYuan MCP Server - Streamable HTTP Transport
 *
 * Usage:
 *   node http.js --token <API_TOKEN> [--baseUrl <BASE_URL>] [--port <PORT>]
 *
 * Local patch: upstream attaches one StreamableHTTPServerTransport and one
 * SiyuanMCPServer to the whole process. After the first MCP session closes,
 * the transport keeps its session id and every later `initialize` is rejected
 * with "Invalid Request: Server already initialized".
 *
 * This version creates a fresh SiyuanMCPServer + transport per session and
 * routes requests by the Mcp-Session-Id header.
 */

import { createServer, IncomingMessage, ServerResponse } from 'node:http';
import { randomUUID } from 'node:crypto';
import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js';
import { isInitializeRequest } from '@modelcontextprotocol/sdk/types.js';
import { SiyuanMCPServer } from '../core/server.js';
import type { ServerConfig } from '../core/types.js';

/**
 * 解析命令行参数
 */
function parseArgs(): Partial<ServerConfig> & { port?: number } {
  const args = process.argv.slice(2);
  const config: Partial<ServerConfig> & { port?: number } = {};

  for (let i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--token':
        if (i + 1 < args.length) {
          config.token = args[++i];
        }
        break;
      case '--baseUrl':
        if (i + 1 < args.length) {
          config.baseUrl = args[++i];
        }
        break;
      case '--port':
      case '-p':
        if (i + 1 < args.length) {
          config.port = parseInt(args[++i]);
        }
        break;
      case '--verbose':
      case '--debug':
        config.verbose = true;
        break;
      case '--help':
      case '-h':
        printHelp();
        process.exit(0);
    }
  }

  return config;
}

/**
 * 打印帮助信息
 */
function printHelp(): void {
  console.log(`
SiYuan MCP Server (HTTP/SSE Transport)

Usage:
  node http.js --token <API_TOKEN> [OPTIONS]

Required:
  --token <string>      SiYuan API token

Options:
  --baseUrl <string>    SiYuan base URL (default: http://127.0.0.1:6806)
  --port, -p <number>   HTTP server port (default: 3000)
  --verbose, --debug    Enable verbose logging
  --help, -h            Show this help message

Example:
  node http.js --token YOUR_API_TOKEN
  node http.js --token YOUR_API_TOKEN --port 3000
  node http.js --token YOUR_API_TOKEN --baseUrl http://192.168.1.100:6806 --port 8080

Endpoints:
  GET  /mcp    - Establish SSE connection
  POST /mcp    - Send JSON-RPC message
  DELETE /mcp  - Close session
  `);
}

/**
 * 解析请求体
 */
async function parseRequestBody(req: IncomingMessage): Promise<unknown> {
  return new Promise((resolve, reject) => {
    let body = '';
    req.on('data', (chunk) => {
      body += chunk.toString();
    });
    req.on('end', () => {
      try {
        resolve(body ? JSON.parse(body) : undefined);
      } catch (error) {
        reject(error);
      }
    });
    req.on('error', reject);
  });
}

function getSessionId(req: IncomingMessage): string | undefined {
  const value = req.headers['mcp-session-id'];
  return Array.isArray(value) ? value[0] : value;
}

function sendJsonError(
  res: ServerResponse,
  status: number,
  code: number,
  message: string
): void {
  res.writeHead(status, { 'Content-Type': 'application/json' });
  res.end(
    JSON.stringify({
      jsonrpc: '2.0',
      error: { code, message },
      id: null,
    })
  );
}

/**
 * 主函数
 */
async function main() {
  const config = parseArgs();

  // 从环境变量读取默认值
  config.token = config.token || process.env.SIYUAN_TOKEN;
  config.baseUrl = config.baseUrl || process.env.SIYUAN_BASE_URL;
  config.verbose =
    config.verbose || process.env.SIYUAN_VERBOSE === '1' || process.env.SIYUAN_DEBUG === '1';

  // 验证必需参数
  if (!config.token) {
    console.error('Error: --token is required (or set SIYUAN_TOKEN)\n');
    printHelp();
    process.exit(1);
  }

  // 设置默认值
  const serverConfig: ServerConfig = {
    token: config.token,
    baseUrl: config.baseUrl || 'http://127.0.0.1:6806',
    name: 'siyuan-mcp-server-http',
    version: '0.1.0',
    verbose: config.verbose,
  };

  const port = config.port || 3000;

  // Browser origins allowed to call the endpoint. Empty by default: Pi's MCP
  // client is a local Node process and sends no Origin header.
  const allowedOrigins = new Set(
    (process.env.SIYUAN_MCP_ALLOWED_ORIGINS ?? '')
      .split(',')
      .map((origin) => origin.trim())
      .filter(Boolean)
  );

  // One transport per MCP session. A transport is bound to one SDK Server
  // instance, so each session also gets its own SiyuanMCPServer.
  const transports = new Map<string, StreamableHTTPServerTransport>();

  async function createSession(): Promise<StreamableHTTPServerTransport> {
    const mcpServer = new SiyuanMCPServer(serverConfig);
    const logger = mcpServer.getLogger();

    const transport = new StreamableHTTPServerTransport({
      sessionIdGenerator: () => randomUUID(),
      onsessioninitialized: async (id: string) => {
        transports.set(id, transport);
        logger.info(`Session initialized: ${id}`);
      },
      onsessionclosed: async (id: string) => {
        transports.delete(id);
        logger.info(`Session closed: ${id}`);
      },
    });

    transport.onclose = () => {
      if (transport.sessionId) {
        transports.delete(transport.sessionId);
      }
    };

    await mcpServer.getMCPServer().connect(transport);
    return transport;
  }

  // 创建 HTTP 服务器
  const httpServer = createServer(async (req: IncomingMessage, res: ServerResponse) => {
    const origin = req.headers.origin;
    if (origin && !allowedOrigins.has(origin)) {
      res.writeHead(403);
      res.end('Origin Not Allowed');
      return;
    }

    // 设置 CORS 头
    if (origin) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
    }
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, DELETE, OPTIONS');
    res.setHeader(
      'Access-Control-Allow-Headers',
      'Content-Type, Mcp-Session-Id, Mcp-Protocol-Version'
    );

    // 处理 OPTIONS 预检请求
    if (req.method === 'OPTIONS') {
      res.writeHead(204);
      res.end();
      return;
    }

    // 只处理 /mcp 路径
    if (req.url !== '/mcp') {
      res.writeHead(404);
      res.end('Not Found');
      return;
    }

    try {
      if (req.method === 'POST') {
        const parsedBody = await parseRequestBody(req);
        const sessionId = getSessionId(req);
        let transport = sessionId ? transports.get(sessionId) : undefined;

        if (!transport) {
          if (!sessionId && isInitializeRequest(parsedBody)) {
            transport = await createSession();
          } else if (sessionId) {
            sendJsonError(res, 404, -32001, 'Session not found');
            return;
          } else {
            sendJsonError(res, 400, -32000, 'Bad Request: No valid session ID provided');
            return;
          }
        }

        await transport.handleRequest(req, res, parsedBody);
      } else if (req.method === 'GET' || req.method === 'DELETE') {
        const sessionId = getSessionId(req);
        if (!sessionId) {
          sendJsonError(res, 400, -32000, 'Bad Request: Mcp-Session-Id header is required');
          return;
        }

        const transport = transports.get(sessionId);
        if (!transport) {
          sendJsonError(res, 404, -32001, 'Session not found');
          return;
        }

        await transport.handleRequest(req, res);
      } else {
        res.writeHead(405, { Allow: 'GET, POST, DELETE, OPTIONS' });
        res.end('Method Not Allowed');
      }
    } catch (error) {
      console.error(`[SiYuan-MCP] Request error: ${error}`);
      if (!res.headersSent) {
        res.writeHead(500);
        res.end(`Internal Server Error: ${error}`);
      }
    }
  });

  // 启动服务器
  httpServer.listen(port, () => {
    console.log(`
✅ SiYuan MCP Server (HTTP/SSE) is running!

Server Info:
  - Port: ${port}
  - Endpoint: http://localhost:${port}/mcp
  - SiYuan Base URL: ${serverConfig.baseUrl}

Available Methods:
  - GET  http://localhost:${port}/mcp - Establish SSE connection
  - POST http://localhost:${port}/mcp - Send JSON-RPC message
  - DELETE http://localhost:${port}/mcp - Close session

Press Ctrl+C to stop the server.
    `);
  });

  // 优雅关闭
  process.on('SIGINT', async () => {
    console.log('\nShutting down server...');
    httpServer.close();
    await Promise.all(Array.from(transports.values(), (transport) => transport.close()));
    process.exit(0);
  });
}

// 错误处理
process.on('unhandledRejection', (error) => {
  console.error('Unhandled rejection:', error);
  process.exit(1);
});

// 启动服务器
main().catch((error) => {
  console.error('Fatal error:', error);
  process.exit(1);
});
