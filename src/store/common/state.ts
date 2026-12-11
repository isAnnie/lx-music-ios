import { NativeModules, Platform, StatusBar } from 'react-native'
import { type NAV_ID_Type, type COMPONENT_IDS } from '@/config/constant'

export interface SafeAreaInsets {
  top: number
  bottom: number
  left: number
  right: number
}

export interface InitState {
  fontSize: number
  statusbarHeight: number
  safeAreaInsets: SafeAreaInsets
  componentIds: Partial<Record<COMPONENT_IDS, string>>
  navActiveId: NAV_ID_Type
  lastNavActiveId: NAV_ID_Type
  sourceNames: Record<LX.OnlineSource | 'all', string>
  bgPic: string | null
}

const initData = {}

const readNativeInsets = (): SafeAreaInsets => {
  const mod = NativeModules.UtilsModule as {
    statusBarHeight?: number
    safeAreaInsets?: SafeAreaInsets
  } | undefined
  if (mod?.safeAreaInsets) {
    return {
      top: mod.safeAreaInsets.top ?? 0,
      bottom: mod.safeAreaInsets.bottom ?? 0,
      left: mod.safeAreaInsets.left ?? 0,
      right: mod.safeAreaInsets.right ?? 0,
    }
  }
  const top = Platform.OS === 'ios'
    ? (mod?.statusBarHeight ?? 44)
    : (StatusBar.currentHeight ?? mod?.statusBarHeight ?? 0)
  return { top, bottom: 0, left: 0, right: 0 }
}

const initialInsets = readNativeInsets()

const state: InitState = {
  fontSize: global.lx.fontSize,
  statusbarHeight: initialInsets.top,
  safeAreaInsets: initialInsets,
  componentIds: {},
  navActiveId: 'nav_search',
  lastNavActiveId: 'nav_search',
  sourceNames: initData as InitState['sourceNames'],
  bgPic: null,
}


export default state
