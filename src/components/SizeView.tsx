import { memo, useCallback, useRef, useEffect } from 'react'
import { type LayoutChangeEvent, StyleSheet, View, Dimensions, Platform } from 'react-native'
import StatusBar from '@/components/common/StatusBar'
import commonState from '@/store/common/state'
import settingState from '@/store/setting/state'
import { setSafeAreaInsets } from '@/core/common'
import { windowSizeTools, getWindowSize } from '@/utils/windowSizeTools'
import { getSafeAreaInsets, onWindowSizeChange } from '@/utils/nativeModules/utils'

const getStatusbarHeight = (winHeight: number, layoutHeight: number, topInset: number) => {
  // iOS 全屏 + drawBehind 时仍需保留安全区，否则顶栏会落入系统状态栏不可点区域
  if (Platform.OS === 'ios') return topInset

  const height = (!settingState.setting['common.alwaysKeepStatusbarHeight'] &&
          parseFloat(winHeight.toFixed(2)) >= parseFloat(layoutHeight.toFixed(2)))
    ? 0
    : topInset

  return height
}

export default memo(() => {
  const currentHeightRef = useRef(commonState.statusbarHeight)
  const currentInsetsRef = useRef(commonState.safeAreaInsets)
  const sizeRef = useRef([0, 0])
  const dimensionsChangedRef = useRef(true)

  const applyInsets = useCallback((rawTop: number, bottom: number, left: number, right: number, winHeight?: number, layoutHeight?: number) => {
    const top = winHeight != null && layoutHeight != null
      ? getStatusbarHeight(winHeight, layoutHeight, rawTop)
      : (Platform.OS === 'ios' ? rawTop : getStatusbarHeight(sizeRef.current[0], sizeRef.current[1] || rawTop, rawTop))

    const next = { top, bottom, left, right }
    const prev = currentInsetsRef.current
    if (
      prev.top != next.top ||
      prev.bottom != next.bottom ||
      prev.left != next.left ||
      prev.right != next.right
    ) {
      currentInsetsRef.current = next
      currentHeightRef.current = top
      setSafeAreaInsets(next)
    }
  }, [])

  const handleLayout = useCallback(({ nativeEvent: { layout } }: LayoutChangeEvent | { nativeEvent: { layout: { width: number, height: number } } }) => {
    if (!dimensionsChangedRef.current) return
    void Promise.all([getWindowSize(), getSafeAreaInsets()]).then(([size, insets]) => {
      dimensionsChangedRef.current = false
      sizeRef.current = [size.height, layout.height]
      const topInset = insets.top || StatusBar.currentHeight || 0
      applyInsets(topInset, insets.bottom, insets.left, insets.right, size.height, layout.height)
      const currentSize = windowSizeTools.getSize()
      if (currentSize.width != layout.width || currentSize.height != layout.height) {
        windowSizeTools.setWindowSize(layout.width, layout.height)
      }
    })
  }, [applyInsets])

  useEffect(() => {
    const subscription = Dimensions.addEventListener('change', () => {
      dimensionsChangedRef.current = true
    })

    const removeWindowSize = onWindowSizeChange((event) => {
      dimensionsChangedRef.current = true
      if (event.safeAreaInsets) {
        const topInset = event.safeAreaInsets.top || StatusBar.currentHeight || 0
        applyInsets(
          topInset,
          event.safeAreaInsets.bottom,
          event.safeAreaInsets.left,
          event.safeAreaInsets.right,
          sizeRef.current[0],
          sizeRef.current[1],
        )
      }
    })

    const handleSettingUpdate = (keys: Array<keyof LX.AppSetting>) => {
      if (!keys.includes('common.alwaysKeepStatusbarHeight') || !sizeRef.current[1]) return
      const topInset = currentInsetsRef.current.top || StatusBar.currentHeight || 0
      applyInsets(
        topInset,
        currentInsetsRef.current.bottom,
        currentInsetsRef.current.left,
        currentInsetsRef.current.right,
        sizeRef.current[0],
        sizeRef.current[1],
      )
    }
    global.state_event.on('configUpdated', handleSettingUpdate)

    return () => {
      subscription.remove()
      removeWindowSize()
      global.state_event.off('configUpdated', handleSettingUpdate)
    }
  }, [applyInsets])

  return (<View pointerEvents="none" style={StyleSheet.absoluteFill} onLayout={handleLayout} />)
}, () => true)
