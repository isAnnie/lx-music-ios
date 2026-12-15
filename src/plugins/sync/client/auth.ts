import { request as fetchResponse, SyncRequestError, generateRsaKey } from './utils'
import { getSyncAuthKey, setSyncAuthKey } from '../data'
import log from '../log'
import { aesDecrypt, aesEncrypt, rsaDecrypt } from '../utils'
import { getDeviceName } from '@/utils/nativeModules/utils'
import { toMD5 } from '@/utils/tools'
import { SYNC_CODE } from '../constants'

const request = async(url: string, options?: RequestInit) => {
  const stage = url.slice(url.lastIndexOf('/') + 1)
  const response = await fetchResponse(url, options).catch((error: unknown) => {
    if (error instanceof SyncRequestError) throw new Error(stage + ' · ' + error.message)
    throw new Error('同步网络请求失败 (' + stage + ')')
  })
  log.info('[sync] ' + stage + ' HTTP ' + response.code)
  if (stage != 'ah' && response.code != 200) throw new Error('同步服务 HTTP ' + response.code)
  return response
}

const hello = async(urlInfo: LX.Sync.UrlInfo) => request(`${urlInfo.httpProtocol}//${urlInfo.hostPath}/hello`)
  .then(({ text }) => {
    if (text == SYNC_CODE.helloMsg) return true
    if (text.startsWith('Hello~::^-^::')) {
      const verRxp = /v(\d+)/
      let result = verRxp.exec(text)?.[1]
      if (result != null) {
        const servVer = parseInt(result)
        const localVer = parseInt(verRxp.exec(SYNC_CODE.helloMsg)![1])
        if (servVer > localVer) throw new Error(SYNC_CODE.highServiceVersion)
        else if (servVer < localVer) throw new Error(SYNC_CODE.lowServiceVersion)
      }
    }
    return false
  })

const getServerId = async(urlInfo: LX.Sync.UrlInfo) => request(`${urlInfo.httpProtocol}//${urlInfo.hostPath}/id`)
  .then(({ text }) => {
    if (!text.startsWith(SYNC_CODE.idPrefix)) return ''
    return text.replace(SYNC_CODE.idPrefix, '')
  })

const codeAuth = async(urlInfo: LX.Sync.UrlInfo, serverId: string, authCode: string) => {
  let key = toMD5(authCode).substring(0, 16)
  // const iv = Buffer.from(key.split('').reverse().join('')).toString('base64')
  key = Buffer.from(key).toString('base64')
  let { publicKey, privateKey } = await generateRsaKey()
  publicKey = publicKey.replace(/\s/g, '')
    .replace('-----BEGIN PUBLIC KEY-----', '')
    .replace('-----END PUBLIC KEY-----', '')
  const msg = aesEncrypt(`${SYNC_CODE.authMsg}\n${publicKey}\n${await getDeviceName()}\nlx_music_mobile`, key)
  if (!msg) throw new Error('同步请求加密失败')
  return request(`${urlInfo.httpProtocol}//${urlInfo.hostPath}/ah`, { headers: { m: msg } }).then(async({ text, code }) => {
    switch (text) {
      case SYNC_CODE.msgBlockedIp:
        throw new Error(SYNC_CODE.msgBlockedIp)
      case SYNC_CODE.authFailed:
        throw new Error(SYNC_CODE.authFailed)
      default:
        if (code != 200) throw new Error('同步认证 HTTP ' + code)
    }
    let msg
    try {
      msg = rsaDecrypt(Buffer.from(text, 'base64'), privateKey).toString()
    } catch {
      throw new Error('同步配对响应解密失败')
    }
    if (!msg) throw new Error('同步配对响应解密失败')
    let info: LX.Sync.KeyInfo
    try {
      info = JSON.parse(msg)
      if (typeof info?.clientId != 'string' || !info.clientId || typeof info.key != 'string' || !info.key) throw new Error()
    } catch {
      throw new Error('同步配对响应格式异常')
    }
    await setSyncAuthKey(serverId, info)
    return info
  })
}

const keyAuth = async(urlInfo: LX.Sync.UrlInfo, keyInfo: LX.Sync.KeyInfo) => {
  const msg = aesEncrypt(SYNC_CODE.authMsg + await getDeviceName(), keyInfo.key)
  if (!msg) throw new Error('同步请求加密失败')
  return request(`${urlInfo.httpProtocol}//${urlInfo.hostPath}/ah`, { headers: { i: keyInfo.clientId, m: msg } }).then(async({ text, code }) => {
    if (text == SYNC_CODE.msgBlockedIp) throw new Error(SYNC_CODE.msgBlockedIp)
    if (text == SYNC_CODE.authFailed) throw new Error(SYNC_CODE.authFailed)
    if (code != 200) throw new Error('同步认证 HTTP ' + code)
    let reply
    try {
      reply = aesDecrypt(text, keyInfo.key)
    } catch {
      throw new Error('同步重连响应解密失败')
    }
    if (!reply) throw new Error('同步重连响应解密失败')
    if (reply != SYNC_CODE.helloMsg) throw new Error('同步重连响应格式异常')
  })
}

const auth = async(urlInfo: LX.Sync.UrlInfo, serverId: string, authCode?: string) => {
  if (authCode) return codeAuth(urlInfo, serverId, authCode)
  const keyInfo = await getSyncAuthKey(serverId)
  if (!keyInfo) throw new Error(SYNC_CODE.missingAuthCode)
  await keyAuth(urlInfo, keyInfo)
  return keyInfo
}

export default async(urlInfo: LX.Sync.UrlInfo, authCode?: string) => {
  if (!await hello(urlInfo)) throw new Error(SYNC_CODE.connectServiceFailed)
  const serverId = await getServerId(urlInfo)
  if (!serverId) throw new Error(SYNC_CODE.getServiceIdFailed)
  return auth(urlInfo, serverId, authCode?.trim())
}
