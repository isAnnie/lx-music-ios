import { useTheme } from '@/store/theme/hook'
import { NativeModules, Platform, StatusBar as RNStatusBar } from 'react-native'

const StatusBar = function() {
  const theme = useTheme()
  const statusBarStyle = theme.isDark ? 'light-content' : 'dark-content'
  return <RNStatusBar backgroundColor="rgba(0,0,0,0)" barStyle={statusBarStyle} translucent={true} />
}

const iosStatusBarHeight = Platform.OS === 'ios'
  ? (NativeModules.UtilsModule?.statusBarHeight ?? 44)
  : 0

StatusBar.currentHeight = RNStatusBar.currentHeight ?? iosStatusBarHeight
StatusBar.setBarStyle = RNStatusBar.setBarStyle

export default StatusBar
