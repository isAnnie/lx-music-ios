#!/usr/bin/env node
/**
 * Patch react-native-track-player iOS bridge so method signatures match JS/Android.
 *
 * Without this, Release builds crash when updating Now Playing metadata:
 *   -[__NSArrayM objectAtIndexedSubscript:]: index 3 beyond bounds [0 .. 2]
 * because JS passes (metadata, isPlaying) but iOS only declared (metadata).
 */
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const bridgePath = path.join(
  root,
  'node_modules/react-native-track-player/ios/RNTrackPlayer/RNTrackPlayerBridge.m',
)
const swiftPath = path.join(
  root,
  'node_modules/react-native-track-player/ios/RNTrackPlayer/RNTrackPlayer.swift',
)

const bridgeMarker = 'updateNowPlayingMetadata:(NSDictionary *)metadata\n                  isPlaying:(BOOL)isPlaying'
const swiftMarker = 'updateNowPlayingMetadata:isPlaying:resolver:rejecter:'

function fail(message) {
  console.error(`[patch-track-player-ios] ${message}`)
  process.exit(1)
}

function patchBridge(content) {
  if (content.includes(bridgeMarker)) return { content, changed: false }

  const oldBlock = `RCT_EXTERN_METHOD(updateNowPlayingMetadata:(NSDictionary *)metadata
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject);

@end`

  const newBlock = `RCT_EXTERN_METHOD(updateNowPlayingMetadata:(NSDictionary *)metadata
                  isPlaying:(BOOL)isPlaying
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject);

RCT_EXTERN_METHOD(updateNowPlayingTitles:(NSDictionary *)titles
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject);

@end`

  if (!content.includes(oldBlock)) {
    fail(`unexpected bridge content, cannot patch: ${bridgePath}`)
  }
  return { content: content.replace(oldBlock, newBlock), changed: true }
}

function patchSwift(content) {
  if (content.includes(swiftMarker) && content.includes('updateNowPlayingTitles:resolver:rejecter:')) {
    return { content, changed: false }
  }

  const oldBlock = `    @objc(clearNowPlayingMetadata:rejecter:)
    public func clearNowPlayingMetadata(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
        player.nowPlayingInfoController.clear()
    }

    @objc(updateNowPlayingMetadata:resolver:rejecter:)
    public func updateNowPlayingMetadata(metadata: [String: Any], resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
        Metadata.update(for: player, with: metadata)
    }

    // MARK: - QueuedAudioPlayer Event Handlers`

  const newBlock = `    @objc(clearNowPlayingMetadata:rejecter:)
    public func clearNowPlayingMetadata(resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
        player.nowPlayingInfoController.clear()
        resolve(NSNull())
    }

    // Keep signature aligned with Android/JS: metadata + isPlaying + promise.
    // Missing isPlaying caused RN release builds to read _argumentBlocks[3]
    // and crash with "index 3 beyond bounds [0 .. 2]".
    @objc(updateNowPlayingMetadata:isPlaying:resolver:rejecter:)
    public func updateNowPlayingMetadata(metadata: [String: Any], isPlaying: Bool, resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
        Metadata.update(for: player, with: metadata)
        // iOS Now Playing playback state is driven by AVPlayer; isPlaying is accepted for API parity.
        resolve(NSNull())
    }

    @objc(updateNowPlayingTitles:resolver:rejecter:)
    public func updateNowPlayingTitles(titles: [String: Any], resolve: RCTPromiseResolveBlock, reject: RCTPromiseRejectBlock) {
        var metadata: [String: Any] = [:]
        if let title = (titles["lyric"] as? String) ?? (titles["title"] as? String) {
            metadata["title"] = title
        }
        if let artist = titles["artist"] as? String {
            metadata["artist"] = artist
        }
        if let album = titles["album"] as? String {
            metadata["album"] = album
        }
        if !metadata.isEmpty {
            Metadata.update(for: player, with: metadata)
        }
        resolve(NSNull())
    }

    // MARK: - QueuedAudioPlayer Event Handlers`

  if (!content.includes(oldBlock)) {
    // Already partially patched or upstream changed — verify required markers.
    if (content.includes(swiftMarker)) {
      return { content, changed: false }
    }
    fail(`unexpected Swift content, cannot patch: ${swiftPath}`)
  }
  return { content: content.replace(oldBlock, newBlock), changed: true }
}

if (!fs.existsSync(bridgePath) || !fs.existsSync(swiftPath)) {
  fail('react-native-track-player iOS sources not found; run npm install first')
}

const bridge = patchBridge(fs.readFileSync(bridgePath, 'utf8'))
const swift = patchSwift(fs.readFileSync(swiftPath, 'utf8'))

if (bridge.changed) fs.writeFileSync(bridgePath, bridge.content)
if (swift.changed) fs.writeFileSync(swiftPath, swift.content)

if (bridge.changed || swift.changed) {
  console.log('[patch-track-player-ios] patched Now Playing metadata/titles for iOS')
} else {
  console.log('[patch-track-player-ios] already patched')
}
