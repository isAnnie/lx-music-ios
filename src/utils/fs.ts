import { NativeModules, Platform } from 'react-native'
import RNFS from 'react-native-fs'
// @ts-expect-error pako has no bundled types
import pako from 'pako'
import { Buffer } from '@craftzdog/react-native-buffer'
import type {
  OpenDocumentOptions,
  Encoding,
  HashAlgorithm,
  FileType,
} from 'react-native-file-system'

export type { FileType }

const isIOS = Platform.OS === 'ios'

// 仅在 Android 上加载 react-native-file-system，避免 iOS 端访问不存在的原生模块
const androidFS = isIOS
  ? null
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  : require('react-native-file-system') as typeof import('react-native-file-system')

export const extname = (name: string) => name.lastIndexOf('.') > 0 ? name.substring(name.lastIndexOf('.') + 1) : ''

export const temporaryDirectoryPath = isIOS ? RNFS.CachesDirectoryPath : androidFS!.Dirs.CacheDir
export const externalStorageDirectoryPath = isIOS ? RNFS.DocumentDirectoryPath : androidFS!.Dirs.SDCardDir
export const privateStorageDirectoryPath = isIOS ? RNFS.DocumentDirectoryPath : androidFS!.Dirs.DocumentDir

export const getExternalStoragePaths = async(is_removable?: boolean) => {
  if (isIOS) return [RNFS.DocumentDirectoryPath]
  return androidFS!.getExternalStoragePaths(is_removable)
}

export const selectManagedFolder = async(isPersist: boolean = false) => {
  if (isIOS) {
    return {
      path: RNFS.DocumentDirectoryPath,
      uri: RNFS.DocumentDirectoryPath,
      name: 'Documents',
      type: 'directory' as const,
      size: 0,
      lastModified: Date.now(),
    }
  }
  return androidFS!.AndroidScoped.openDocumentTree(isPersist)
}

export const selectFile = async(options: OpenDocumentOptions) => {
  if (isIOS) {
    const file = await NativeModules.UtilsModule.openDocument(options ?? {}) as {
      path?: string
      uri?: string
      name?: string
      size?: number
      type?: string
      data?: string
    } | null
    if (!file) return null
    // 与 Android openDocument 对齐：业务侧统一使用 file.data 作为可读路径
    const path = file.data || file.path || file.uri || ''
    return {
      ...file,
      path,
      uri: file.uri || path,
      name: file.name || path.split('/').pop() || '',
      data: path,
    }
  }
  return androidFS!.AndroidScoped.openDocument(options)
}

export const removeManagedFolder = async(path: string) => {
  if (isIOS) return
  return androidFS!.AndroidScoped.releasePersistableUriPermission(path)
}

export const getManagedFolders = async() => {
  if (isIOS) return []
  return androidFS!.AndroidScoped.getPersistedUriPermissions()
}

export const getPersistedUriList = async() => {
  if (isIOS) return []
  return androidFS!.AndroidScoped.getPersistedUriPermissions()
}

export const readDir = async(path: string) => {
  if (isIOS) {
    const items = await RNFS.readDir(path)
    return items.map(item => ({
      path: item.path,
      name: item.name,
      size: item.size,
      type: (item.isDirectory() ? 'directory' : 'file') as 'directory' | 'file',
      lastModified: item.mtime ? item.mtime.getTime() : 0,
      mimeType: '',
    })) as unknown as FileType[]
  }
  return androidFS!.FileSystem.ls(path)
}

export const unlink = async(path: string) => {
  if (isIOS) {
    if (await RNFS.exists(path)) await RNFS.unlink(path)
    return
  }
  return androidFS!.FileSystem.unlink(path)
}

export const mkdir = async(path: string) => {
  if (isIOS) {
    await RNFS.mkdir(path)
    return
  }
  return androidFS!.FileSystem.mkdir(path)
}

export const stat = async(path: string): Promise<FileType> => {
  if (isIOS) {
    const s = await RNFS.stat(path)
    const name = s.path.substring(s.path.lastIndexOf('/') + 1)
    return {
      path: s.path,
      name,
      size: s.size,
      isDirectory: s.isDirectory(),
      isFile: s.isFile(),
      canRead: true,
      canWrite: true,
      mimeType: '',
      lastModified: s.mtime ? Number(s.mtime) : 0,
    } as unknown as FileType
  }
  return androidFS!.FileSystem.stat(path)
}

export const hash = async(path: string, algorithm: HashAlgorithm) => {
  if (isIOS) {
    const algMap: Record<string, string> = {
      MD5: 'md5',
      SHA1: 'sha1',
      'SHA-256': 'sha256',
      'SHA-512': 'sha512',
    }
    return RNFS.hash(path, algMap[algorithm] ?? 'md5')
  }
  return androidFS!.FileSystem.hash(path, algorithm)
}

export const readFile = async(path: string, encoding?: Encoding) => {
  if (isIOS) {
    return RNFS.readFile(path, encoding === 'base64' ? 'base64' : 'utf8')
  }
  return androidFS!.FileSystem.readFile(path, encoding)
}

export const moveFile = async(fromPath: string, toPath: string) => {
  if (isIOS) {
    await RNFS.moveFile(fromPath, toPath)
    return
  }
  return androidFS!.FileSystem.mv(fromPath, toPath)
}

export const gzipFile = async(fromPath: string, toPath: string) => {
  if (isIOS) {
    const b64 = await RNFS.readFile(fromPath, 'base64')
    const compressed = pako.gzip(Buffer.from(b64, 'base64'))
    await RNFS.writeFile(toPath, Buffer.from(compressed).toString('base64'), 'base64')
    return
  }
  return androidFS!.FileSystem.gzipFile(fromPath, toPath)
}

export const unGzipFile = async(fromPath: string, toPath: string) => {
  if (isIOS) {
    const b64 = await RNFS.readFile(fromPath, 'base64')
    const decompressed = pako.ungzip(Buffer.from(b64, 'base64'))
    await RNFS.writeFile(toPath, Buffer.from(decompressed).toString('base64'), 'base64')
    return
  }
  return androidFS!.FileSystem.unGzipFile(fromPath, toPath)
}

export const gzipString = async(data: string, encoding?: Encoding) => {
  if (isIOS) {
    const input = encoding === 'base64' ? Buffer.from(data, 'base64') : Buffer.from(data, 'utf8')
    const compressed = pako.gzip(input)
    return Buffer.from(compressed).toString('base64')
  }
  return androidFS!.FileSystem.gzipString(data, encoding)
}

export const unGzipString = async(data: string, encoding?: Encoding) => {
  if (isIOS) {
    const decompressed = pako.ungzip(Buffer.from(data, 'base64'))
    return Buffer.from(decompressed).toString(encoding === 'base64' ? 'base64' : 'utf8')
  }
  return androidFS!.FileSystem.unGzipString(data, encoding)
}

export const existsFile = async(path: string) => {
  if (isIOS) return RNFS.exists(path)
  return androidFS!.FileSystem.exists(path)
}

export const rename = async(path: string, name: string) => {
  if (isIOS) {
    const dir = path.substring(0, path.lastIndexOf('/'))
    await RNFS.moveFile(path, `${dir}/${name}`)
    return
  }
  return androidFS!.FileSystem.rename(path, name)
}

export const writeFile = async(path: string, data: string, encoding?: Encoding) => {
  if (isIOS) {
    await RNFS.writeFile(path, data, encoding === 'base64' ? 'base64' : 'utf8')
    return
  }
  return androidFS!.FileSystem.writeFile(path, data, encoding)
}

export const appendFile = async(path: string, data: string, encoding?: Encoding) => {
  if (isIOS) {
    await RNFS.appendFile(path, data, encoding === 'base64' ? 'base64' : 'utf8')
    return
  }
  return androidFS!.FileSystem.appendFile(path, data, encoding)
}

export const downloadFile = (url: string, path: string, options: Omit<RNFS.DownloadFileOptions, 'fromUrl' | 'toFile'> = {}) => {
  if (!options.headers) {
    options.headers = {
      'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
    }
  }
  return RNFS.downloadFile({
    fromUrl: url,
    toFile: path,
    ...options,
  })
}

export const stopDownload = (jobId: number) => {
  RNFS.stopDownload(jobId)
}
