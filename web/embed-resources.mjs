// Generate WASI-only Swift data directly from the two native resource files.
// No duplicate hand-maintained rules or browser network dependency.
import { readFileSync, writeFileSync } from 'node:fs'
const base = new URL('../PuzzleCore/Sources/PuzzleCore/', import.meta.url)
const entries = ['packs', 'store'].map(name => {
  const b64 = readFileSync(new URL('Resources/' + name + '.json', base)).toString('base64')
  // Swift's multiline string avoids an enormous single source line.
  const chunks = b64.match(/.{1,100}/g).join('\n')
  return `    case "${name}": return Data(base64Encoded: """\n${chunks}\n""", options: .ignoreUnknownCharacters)`
})
writeFileSync(new URL('WasiBundledResources.generated.swift', base),
  `#if os(WASI)\nimport Foundation\nfunc wasiBundledResource(_ name: String) -> Data? {\n  switch name {\n${entries.join('\n')}\n    default: return nil\n  }\n}\n#endif\n`)
