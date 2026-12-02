require 'json'

package = JSON.parse(File.read(File.join(__dir__, 'package.json')))

Pod::Spec.new do |s|
  s.name = 'TiltioCapacitorJitsiMeet'
  s.version = package['version']
  s.summary = package['description']
  s.license = package['license']
  s.homepage = package['repository']['url']
  s.author = package['author']
  s.source = { :git => package['repository']['url'], :tag => s.version.to_s }
  s.source_files = 'ios/Sources/**/*.{swift,h,m,c,cc,mm,cpp}'
  # Capacitor 9 minimum (Jitsi Meet SDK needs 15.1).
  s.ios.deployment_target = '16.0'
  s.dependency 'Capacitor'
  # Pinned: the SDK bundles React Native and WebRTC, and the iOS PiP relies on their internals (see README).
  s.dependency 'JitsiMeetSDK', '13.3.4'
  # The SDK's WebRTC (video track types), for the system PiP (`JitsiSystemPip`).
  s.dependency 'JitsiWebRTC'
  s.swift_version = '5.1'
end
