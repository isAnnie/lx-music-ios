import { Platform } from 'react-native'
import { temporaryDirectoryPath, readDir, unlink, extname } from '@/utils/fs'
import type { MusicMetadata, MusicMetadataFull } from 'react-native-local-media-metadata'

export type { MusicMetadata, MusicMetadataFull }

const isIOS = Platform.OS === 'ios'
const nativeMeta = isIOS
  ? null
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  : require('react-native-local-media-metadata') as typeof import('react-native-local-media-metadata')

export const readMetadata = async(filePath: string): Promise<MusicMetadataFull | null> => {
  if (isIOS) return null
  return nativeMeta!.readMetadata(filePath)
}

export const writeMetadata = async(filePath: string, metadata: MusicMetadata, isOverwrite?: boolean) => {
  if (isIOS) return
  return nativeMeta!.writeMetadata(filePath, metadata, isOverwrite)
}

export const writePic = async(filePath: string, picPath: string) => {
  if (isIOS) return
  return nativeMeta!.writePic(filePath, picPath)
}

export const readLyric = async(filePath: string, isExtract?: boolean): Promise<string> => {
  if (isIOS) return ''
  return nativeMeta!.readLyric(filePath, isExtract)
}

export const writeLyric = async(filePath: string, lyric: string) => {
  if (isIOS) return
  return nativeMeta!.writeLyric(filePath, lyric)
}

let cleared = false
const picCachePath = temporaryDirectoryPath + '/local-media-metadata'

export const scanAudioFiles = async(dirPath: string) => {
  const files = await readDir(dirPath)
  return files.filter(file => {
    if (file.mimeType?.startsWith('audio/')) return true
    const ext = extname(file?.name ?? '').toLowerCase()
    if (['mp3', 'flac', 'ogg', 'wav', 'm4a', 'aac'].includes(ext)) return true
    return false
  }).map(file => file)
}

const clearPicCache = async() => {
  await unlink(picCachePath)
  cleared = true
}

export const readPic = async(dirPath: string): Promise<string> => {
  if (isIOS) return ''
  if (!cleared) await clearPicCache()
  return nativeMeta!.readPic(dirPath, picCachePath)
}
