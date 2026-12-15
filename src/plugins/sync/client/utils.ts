// import { generateKeyPair } from 'crypto'
import { gzipString, unGzipString } from '@/utils/fs'
import { Platform } from 'react-native'
import BackgroundTimer from 'react-native-background-timer'

export class SyncRequestError extends Error {}

const scheduleTimeout = (callback: () => void, delay: number) => {
  const timer = setTimeout(callback, delay)
  return () => clearTimeout(timer)
}

const scheduleBackgroundTimeout = (callback: () => void, delay: number) => {
  const timer = BackgroundTimer.setTimeout(callback, delay)
  return () => BackgroundTimer.clearTimeout(timer)
}

const sleep = (ms: number) => new Promise<void>(resolve => {
  const cancel = Platform.OS == 'ios'
    ? scheduleTimeout(() => resolve(), ms)
    : scheduleBackgroundTimeout(() => resolve(), ms)
  void cancel
})

const fetchOnce = async(url: string, { timeout = 10000, ...options }: RequestInit & { timeout?: number } = {}) => {
  const start = Date.now()
  let phase = '初始化失败'
  let expired = false
  try {
    const controller = new AbortController()
    const abort = () => {
      expired = true
      controller.abort()
    }
    const cancel = Platform.OS == 'ios'
      ? scheduleTimeout(abort, timeout)
      : scheduleBackgroundTimeout(abort, timeout)
    try {
      phase = '连接失败'
      const response = await fetch(url, { ...options, signal: controller.signal })
      phase = '读取响应失败'
      const text = await response.text()
      return { text, code: response.status }
    } finally {
      cancel()
    }
  } catch {
    throw new SyncRequestError((expired ? '请求超时' : phase) + '，耗时 ' + String(Date.now() - start) + ' ms')
  }
}

export const request = async(url: string, options: RequestInit & { timeout?: number } = {}) => {
  // iOS may fail the first LAN request while the Local Network permission sheet is up.
  const maxAttempts = 3
  let lastError: unknown
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      return await fetchOnce(url, options)
    } catch (err) {
      lastError = err
      if (attempt >= maxAttempts || !(err instanceof SyncRequestError)) break
      await sleep(800 * attempt)
    }
  }
  throw lastError
}

// export const aesEncrypt = (text: string, key: string, iv: string) => {
//   const cipher = createCipheriv('aes-128-cbc', Buffer.from(key, 'base64'), Buffer.from(iv, 'base64'))
//   return Buffer.concat([cipher.update(Buffer.from(text)), cipher.final()]).toString('base64')
// }

// export const aesDecrypt = (text: string, key: string, iv: string) => {
//   const decipher = createDecipheriv('aes-128-cbc', Buffer.from(key, 'base64'), Buffer.from(iv, 'base64'))
//   return Buffer.concat([decipher.update(Buffer.from(text, 'base64')), decipher.final()]).toString()
// }

export { generateRsaKey } from '@/utils/nativeModules/crypto'
// export const generateRsaKey = async() => new Promise<{ publicKey: string, privateKey: string }>((resolve, reject) => {
//   generateKeyPair(
//     'rsa',
//     {
//       modulusLength: 2048, // It holds a number. It is the key size in bits and is applicable for RSA, and DSA algorithm only.
//       publicKeyEncoding: {
//         type: 'spki', // Note the type is pkcs1 not spki
//         format: 'pem',
//       },
//       privateKeyEncoding: {
//         type: 'pkcs8', // Note again the type is set to pkcs1
//         format: 'pem',
//         // cipher: "aes-256-cbc", //Optional
//         // passphrase: "", //Optional
//       },
//     },
//     (err, publicKey, privateKey) => {
//       if (err) {
//         reject(err)
//         return
//       }
//       resolve({
//         publicKey,
//         privateKey,
//       })
//     },
//   )
// })


export const encryptMsg = async(keyInfo: LX.Sync.KeyInfo, msg: string): Promise<string> => {
  return msg.length > 1024
    ? 'cg_' + await gzipString(msg)
    : msg
  // if (!keyInfo) return ''
  // return aesEncrypt(msg, keyInfo.key, keyInfo.iv)
}

export const decryptMsg = async(keyInfo: LX.Sync.KeyInfo, enMsg: string): Promise<string> => {
  return enMsg.substring(0, 3) == 'cg_'
    ? unGzipString(enMsg.replace('cg_', ''))
    : enMsg
  // if (!keyInfo) return ''
  // let msg = ''
  // try {
  //   msg = aesDecrypt(enMsg, keyInfo.key, keyInfo.iv)
  // } catch (err) {
  //   console.log(err)
  // }
  // return msg
}


export const parseUrl = (href: string): LX.Sync.UrlInfo => {
  // const url = new URL(host)
  // console.log(host)
  // let hostPath = url.host + url.pathname
  // let href = url.href
  if (href.endsWith('/')) href = href.replace(/\/$/, '')
  // if (href.endsWith('/')) href = href.replace(/\/$/, '')
  const httpProtocol = /^https:/.test(href) ? 'https:' : 'http:'

  console.log({
    wsProtocol: httpProtocol == 'https:' ? 'wss:' : 'ws:',
    httpProtocol,
    hostPath: href.replace(httpProtocol + '//', ''),
    href,
  })

  return {
    wsProtocol: httpProtocol == 'https:' ? 'wss:' : 'ws:',
    httpProtocol,
    hostPath: href.replace(httpProtocol + '//', ''),
    href,
  }
}


export const sendStatus = (status: LX.Sync.Status) => {
  // syncLog.log(JSON.stringify(status))
}
