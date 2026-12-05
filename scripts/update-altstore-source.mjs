#!/usr/bin/env node
import fs from 'node:fs'
import path from 'node:path'
import crypto from 'node:crypto'

const args = process.argv.slice(2)
const getArg = (name, fallback = '') => {
  const idx = args.indexOf(`--${name}`)
  return idx >= 0 && args[idx + 1] ? args[idx + 1] : fallback
}

const repo = getArg('repo')
const version = getArg('version')
const tag = getArg('tag')
const ipaName = getArg('ipa')
const size = Number(getArg('size', '0'))
const ipaPath = getArg('ipa-path', '')

if (!repo || !version || !tag || !ipaName) {
  console.error('Usage: update-altstore-source.mjs --repo <owner/repo> --version <ver> --tag <tag> --ipa <file> --size <bytes> [--ipa-path <path>]')
  process.exit(1)
}

const filePath = path.resolve(process.cwd(), 'apps.json')
const existing = fs.existsSync(filePath) ? JSON.parse(fs.readFileSync(filePath, 'utf8')) : null
const nowDate = new Date().toISOString().replace(/\.\d{3}Z$/, 'Z')
const downloadURL = `https://github.com/${repo}/releases/download/${encodeURIComponent(tag)}/${encodeURIComponent(ipaName)}`
const iconURL = `https://raw.githubusercontent.com/${repo}/main/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png`

let sha256 = getArg('sha256', '')
if (!sha256 && ipaPath && fs.existsSync(ipaPath)) {
  sha256 = crypto.createHash('sha256').update(fs.readFileSync(ipaPath)).digest('hex')
}

const newVersionEntry = {
  version,
  date: nowDate,
  localizedDescription: `LX Music iOS ${version} 自动构建版（支持 lx-music-sync-server 同步与自定义音源）`,
  downloadURL,
  size,
  minOSVersion: '13.4',
}
if (sha256) newVersionEntry.sha256 = sha256

const prevVersions = existing?.apps?.[0]?.versions ?? []
const filteredVersions = prevVersions.filter((v) => v.version !== version && /^\d+\.\d+\.\d+$/.test(v.version))

const source = {
  name: 'LX Music iOS Source',
  identifier: 'cn.toside.music.mobile.source',
  subtitle: 'LX Music iOS 自构建 AltStore 源',
  description: '通过 GitHub Actions 自动构建并分发的 LX Music iOS 版本',
  iconURL,
  website: `https://github.com/${repo}`,
  tintColor: '#4caf50',
  apps: [
    {
      name: 'LX Music',
      bundleIdentifier: 'cn.toside.music.mobile',
      developerName: 'LX Music iOS Build',
      subtitle: '开源免费音乐播放器（支持同步与自定义音源）',
      localizedDescription: '基于 lx-music-mobile 适配 iOS 的音乐播放器，支持后台播放、歌词显示、自定义音源脚本以及 lx-music-sync-server 数据同步。',
      iconURL,
      tintColor: '#4caf50',
      category: 'entertainment',
      // AltStore 需要根级字段（兼容旧版）
      version,
      versionDate: nowDate,
      versionDescription: newVersionEntry.localizedDescription,
      downloadURL,
      size,
      versions: [newVersionEntry, ...filteredVersions].slice(0, 10),
      appPermissions: {
        entitlements: [{ name: 'get-task-allow' }],
        privacy: [
          {
            name: 'LocalNetwork',
            usageDescription: '用于连接局域网内的 LX Music 数据同步服务',
          },
        ],
      },
    },
  ],
  news: [],
}

fs.writeFileSync(filePath, JSON.stringify(source, null, 2) + '\n', 'utf8')
console.log(`Updated apps.json for ${version} (${downloadURL}) sha256=${sha256 || 'n/a'}`)
