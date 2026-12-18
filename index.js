/**
 * dsh-marvis-fixer
 *
 * A DSH Host plugin that registers one `marvis_fix` tool. The tool repairs the
 * recurring Windows network problems that blocked Tencent Marvis (风控), Google
 * Chrome Google-search, and Google Antigravity login/requests during real
 * diagnostics. Each `target` maps to a self-contained PowerShell routine under
 * ./scripts; host-side process execution uses Node's own child_process module,
 * so no extra DSH service is required.
 */
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { fileURLToPath } from 'node:url'
import { dirname, join, basename } from 'node:path'
import { defineTool } from '@deepseek-ai/dsh-tools'

const execFileP = promisify(execFile)
const here = dirname(fileURLToPath(import.meta.url))
const SCRIPTS = join(here, 'scripts')

/** Run one .ps1 with args; returns structured result without throwing. */
async function runScript(scriptFile, args = []) {
  const runner = process.platform === 'win32' ? 'powershell.exe' : 'pwsh'
  try {
    const { stdout, stderr } = await execFileP(
      runner,
      ['-NoProfile', '-NonInteractive', '-NoLogo', '-ExecutionPolicy', 'Bypass', '-File', join(SCRIPTS, scriptFile), ...args],
      { timeout: 150000, windowsHide: true, encoding: 'utf8' },
    )
    return { ok: true, stdout: stdout || '', stderr: stderr || '', code: 0 }
  }
  catch (error) {
    return {
      ok: false,
      stdout: error.stdout || '',
      stderr: error.stderr || String(error.message || error),
      code: typeof error.code === 'number' ? error.code : 1,
    }
  }
}

/** Pull the last line as JSON status emitted by each script. */
function digest(result) {
  const lines = (result.stdout || '').trim().split('\n').filter(Boolean)
  let meta = null
  if (lines.length) {
    try { meta = JSON.parse(lines[lines.length - 1]) } catch { meta = null }
  }
  return {
    ok: result.ok,
    exitCode: result.code,
    status: meta,
    stdout: result.stdout,
    stderr: result.stderr,
  }
}

const TARGETS = [
  'status',
  'tencent_direct',
  'chrome_proxy',
  'antigravity_proxy',
  'antigravity_repatch',
  'proxy_restart',
  'dns_flush',
]

async function executeFix(args, exec) {
  const target = args.target
  const port = Number.isInteger(args.proxy_port) ? args.proxy_port : 7890
  const script = `${target}.ps1`
  if (!TARGETS.includes(target)) {
    return { ok: false, error: `unknown target ${target}`, targets: TARGETS }
  }
  // This plugin drives WinINET / PowerShell / taskkill and is Windows-only.
  // Fail closed with a clear message instead of letting scripts silently no-op.
  if (process.platform !== 'win32') {
    return {
      ok: false,
      platform: process.platform,
      error: 'marvis_fix requires Windows. The system-proxy registry, PowerShell scripts, and process control it uses have no equivalent on macOS/Linux. No changes were made.',
      targets: TARGETS,
    }
  }
  const scriptArgs = [String(port), args.antigravity_exe || '']
  const result = await runScript(script, scriptArgs)
  return digest(result)
}

export const name = 'marvis-fixer'

export const inject = ['tools']

export function apply(ctx) {
  const tool = defineTool({
    name: 'marvis_fix',
    description:
      'Repair Windows network / proxy / DNS problems that block Tencent Marvis risk-control, ' +
      'Chrome Google search, or Google Antigravity login and requests. Each action is idempotent ' +
      'and touches only system proxy, DNS cache, launched apps, or the Antigravity region patch. ' +
      'Choose `target` by symptom; see each value description. Windows host required.',
    parameters: {
      target: {
        type: 'string',
        required: true,
        enum: TARGETS,
        description:
          "'status' - report system proxy (WinINET), env-proxy vars, and DNS resolution state. " +
          "'tencent_direct' - disable the WinINET system proxy and clear HTTP(S)_PROXY env vars so Tencent apps (Marvis/QQ) connect directly, avoiding IP risk-control. " +
          "'chrome_proxy' - relaunch Google Chrome with --proxy-server=http://127.0.0.1:PORT; closes stale processes caching a direct connection. " +
          "'antigravity_proxy' - relaunch Antigravity via a dedicated launcher that injects proxy env vars while leaving the system proxy untouched. " +
          "'antigravity_repatch' - detect and re-apply the Antigravity region-check bypass patch if an app update stripped it. " +
          "'proxy_restart' - restart the Clash-family proxy core so it re-selects a fast node (fixes TLS handshake timeouts). " +
          "'dns_flush' - flush the DNS resolver cache.",
      },
      proxy_port: {
        type: 'integer',
        description: 'Mixed proxy port. Defaults to 7890. Used by chrome_proxy and antigravity_proxy.',
      },
      antigravity_exe: {
        type: 'string',
        description:
          "Absolute path to Antigravity.exe. Defaults to %LOCALAPPDATA%\\Programs\\antigravity\\Antigravity.exe. " +
          'Used by antigravity_proxy and antigravity_repatch.',
      },
    },
    output: {
      schema: {
        type: 'object',
        additionalProperties: true,
        properties: {
          ok: { type: 'boolean', description: 'Whether the repair completed without an unrecoverable error.' },
          exitCode: { type: 'number', description: 'PowerShell exit code.' },
          status: { type: 'object', additionalProperties: true, description: 'Structured per-target status/diagnostic.' },
          error: { type: 'string', description: 'Failure message when applicable.' },
          stdout: { type: 'string' },
          stderr: { type: 'string' },
        },
      },
      render: (_args, value) => {
        let text
        try { text = JSON.stringify(value) } catch { text = String(value) }
        return [{ type: 'text', text }]
      },
    },
    async execute(args, exec) {
      exec.signal?.throwIfAborted?.()
      const value = await executeFix(args, exec)
      exec.signal?.throwIfAborted?.()
      return value
    },
    isConcurrencySafe: () => false,
  })

  ctx.tools.register(tool)
  return () => {}
}
