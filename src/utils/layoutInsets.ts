import { scaleSizeH } from '@/utils/pixelRatio'
import commonState, { type SafeAreaInsets } from '@/store/common/state'
import { PLAYER_BAR_CONTENT_HEIGHT } from '@/config/constant'

export type { SafeAreaInsets }

export const EMPTY_SAFE_AREA_INSETS: SafeAreaInsets = {
  top: 0,
  bottom: 0,
  left: 0,
  right: 0,
}

export const getPlayerBarHeight = (insets: SafeAreaInsets = commonState.safeAreaInsets) => {
  return scaleSizeH(PLAYER_BAR_CONTENT_HEIGHT) + insets.bottom
}

/**
 * 可滚动内容底部留白。
 * - hasPlayerBar: 预留迷你播放条内容高度（用于播放条叠在列表上，或需要与播放条等高的呼吸区）
 * - 始终包含 safe bottom（Home Indicator / 导航条）；若播放条为列布局兄弟且已自行吃掉 bottom inset，调用方传 includeSafeBottom: false
 */
export const getListBottomInset = ({
  hasPlayerBar = false,
  extra = 0,
  insets = commonState.safeAreaInsets,
  includeSafeBottom = true,
}: {
  hasPlayerBar?: boolean
  extra?: number
  insets?: SafeAreaInsets
  includeSafeBottom?: boolean
} = {}) => {
  const safe = includeSafeBottom ? insets.bottom : 0
  const player = hasPlayerBar ? scaleSizeH(PLAYER_BAR_CONTENT_HEIGHT) : 0
  return safe + player + extra
}

export const getPopupBottomInset = (keyboardHeight: number, insets: SafeAreaInsets = commonState.safeAreaInsets) => {
  return Math.max(keyboardHeight, insets.bottom)
}
