import { forwardRef, useCallback, useImperativeHandle, useMemo, useRef, useState } from 'react'
import {
  Animated,
  DrawerLayoutAndroid,
  type DrawerLayoutAndroidProps,
  Keyboard,
  Platform,
  Pressable,
  View,
  type LayoutChangeEvent,
  StyleSheet,
} from 'react-native'
import { usePageVisible } from '@/store/common/hook'
import { type COMPONENT_IDS } from '@/config/constant'

interface Props extends Omit<DrawerLayoutAndroidProps, 'renderNavigationView' | 'drawerWidth'> {
  visibleNavNames: COMPONENT_IDS[]
  widthPercentage: number
  widthPercentageMax?: number
  renderNavigationView: () => React.ReactNode
  drawerWidth?: number
}

export interface DrawerLayoutFixedType {
  openDrawer: () => void
  closeDrawer: () => void
  fixWidth: () => void
}

const AndroidDrawerLayoutFixed = forwardRef<DrawerLayoutFixedType, Props>(({
  visibleNavNames,
  widthPercentage,
  widthPercentageMax,
  children,
  ...props
}, ref) => {
  const drawerLayoutRef = useRef<DrawerLayoutAndroid>(null)
  const [w, setW] = useState<number | `${number}%`>('100%')
  const [drawerWidth, setDrawerWidth] = useState(0)
  const changedRef = useRef({ width: 0, changed: false })

  const fixDrawerWidth = useCallback(() => {
    if (!changedRef.current.width) return
    changedRef.current.changed = true
    setW(changedRef.current.width - 1)
  }, [])

  // 修复 DrawerLayoutAndroid 在导航到其他屏幕再返回后无法打开的问题
  usePageVisible(visibleNavNames, useCallback((visible) => {
    if (!visible || !changedRef.current.width) return
    fixDrawerWidth()
  }, [fixDrawerWidth]))

  useImperativeHandle(ref, () => ({
    openDrawer() {
      drawerLayoutRef.current?.openDrawer()
    },
    closeDrawer() {
      drawerLayoutRef.current?.closeDrawer()
    },
    fixWidth() {
      fixDrawerWidth()
    },
  }), [fixDrawerWidth])

  const handleLayout = useCallback((e: LayoutChangeEvent) => {
    if (changedRef.current.changed) {
      setW('100%')
      changedRef.current.changed = false
    } else {
      const width = e.nativeEvent.layout.width
      if (changedRef.current.width == width) return
      changedRef.current.width = width

      const wp = Math.floor(width * widthPercentage)
      setDrawerWidth(widthPercentageMax ? Math.min(wp, widthPercentageMax) : wp)

      changedRef.current.changed = true
      setW(width - 1)
    }
  }, [widthPercentage, widthPercentageMax])

  return (
    <View
      onLayout={handleLayout}
      style={{ width: w, flex: 1 }}
    >
      <DrawerLayoutAndroid
        ref={drawerLayoutRef}
        keyboardDismissMode="on-drag"
        drawerWidth={drawerWidth}
        {...props}
      >
        <View style={{ marginRight: w == '100%' ? 0 : -1, flex: 1 }}>
          {children}
        </View>
      </DrawerLayoutAndroid>
    </View>
  )
})

/** iOS 无 DrawerLayoutAndroid，用 Animated 侧滑面板兼容同一套 ref API */
const IOSDrawerLayoutFixed = forwardRef<DrawerLayoutFixedType, Props>(({
  visibleNavNames,
  widthPercentage,
  widthPercentageMax,
  children,
  renderNavigationView,
  drawerPosition = 'left',
  drawerBackgroundColor,
  onDrawerOpen,
  onDrawerClose,
}, ref) => {
  const [containerWidth, setContainerWidth] = useState(0)
  const [opened, setOpened] = useState(false)
  const anim = useRef(new Animated.Value(0)).current
  const openedRef = useRef(false)

  const drawerWidth = useMemo(() => {
    if (!containerWidth) return 0
    const wp = Math.floor(containerWidth * widthPercentage)
    return widthPercentageMax ? Math.min(wp, widthPercentageMax) : wp
  }, [containerWidth, widthPercentage, widthPercentageMax])

  const isLeft = drawerPosition !== 'right'

  const animateTo = useCallback((toValue: number, onEnd?: () => void) => {
    Animated.timing(anim, {
      toValue,
      duration: 220,
      useNativeDriver: true,
    }).start(({ finished }) => {
      if (finished) onEnd?.()
    })
  }, [anim])

  const effectiveWidth = drawerWidth || Math.floor((containerWidth || 375) * widthPercentage)

  const openDrawer = useCallback(() => {
    Keyboard.dismiss()
    openedRef.current = true
    setOpened(true)
    requestAnimationFrame(() => {
      animateTo(1, () => { onDrawerOpen?.() })
    })
  }, [animateTo, onDrawerOpen])

  const closeDrawer = useCallback(() => {
    if (!openedRef.current) return
    openedRef.current = false
    animateTo(0, () => {
      setOpened(false)
      onDrawerClose?.()
    })
  }, [animateTo, onDrawerClose])

  usePageVisible(visibleNavNames, useCallback((visible) => {
    if (!visible) closeDrawer()
  }, [closeDrawer]))

  useImperativeHandle(ref, () => ({
    openDrawer,
    closeDrawer,
    fixWidth() {},
  }), [openDrawer, closeDrawer])

  const handleLayout = useCallback((e: LayoutChangeEvent) => {
    const width = e.nativeEvent.layout.width
    if (width && width != containerWidth) setContainerWidth(width)
  }, [containerWidth])

  const drawerTranslateX = anim.interpolate({
    inputRange: [0, 1],
    outputRange: isLeft ? [-Math.max(effectiveWidth, 1), 0] : [Math.max(effectiveWidth, 1), 0],
  })
  const backdropOpacity = anim.interpolate({
    inputRange: [0, 1],
    outputRange: [0, 0.4],
  })

  return (
    <View style={styles.flex} onLayout={handleLayout}>
      <View style={styles.flex}>
        {children}
      </View>
      {opened ? (
        <View style={StyleSheet.absoluteFill} pointerEvents="box-none">
          <Pressable style={StyleSheet.absoluteFill} onPress={closeDrawer}>
            <Animated.View style={[StyleSheet.absoluteFill, { backgroundColor: '#000', opacity: backdropOpacity }]} />
          </Pressable>
          <Animated.View
            style={[
              styles.drawer,
              isLeft ? { left: 0 } : { right: 0 },
              {
                width: effectiveWidth,
                backgroundColor: drawerBackgroundColor ?? '#fff',
                transform: [{ translateX: drawerTranslateX }],
              },
            ]}
          >
            {renderNavigationView()}
          </Animated.View>
        </View>
      ) : null}
    </View>
  )
})

const styles = StyleSheet.create({
  flex: {
    flex: 1,
  },
  drawer: {
    position: 'absolute',
    top: 0,
    bottom: 0,
    elevation: 16,
    shadowColor: '#000',
    shadowOpacity: 0.25,
    shadowRadius: 8,
    shadowOffset: { width: 0, height: 0 },
  },
})

const DrawerLayoutFixed = Platform.OS === 'ios' ? IOSDrawerLayoutFixed : AndroidDrawerLayoutFixed

export default DrawerLayoutFixed
