# CobideskChat for iOS

Live chat from [Cobidesk](https://cobidesk.com) inside your iOS app. Conversations land in the same inbox as your
website widget, with the same bot, departments, business hours and look. iOS 13+, no dependencies.

## Install

Xcode: File > Add Package Dependencies, then enter

```
https://github.com/universoftgroup/cobidesk-chat-ios
```

Or in `Package.swift`:

```swift
.package(url: "https://github.com/universoftgroup/cobidesk-chat-ios", from: "0.1.0")
```

## Use

```swift
import CobideskChat

CobideskChat.configure(widgetKey: "WIDGET_KEY")          // didFinishLaunchingWithOptions
present(CobideskChatViewController(), animated: true)    // opens the chat

CobideskChat.identityProvider = { done in MyAPI.cobideskIdentity(done) }   // signed-in users, optional
CobideskChat.setPushToken(fcmToken)                      // reply notifications, optional
CobideskChat.signOut()                                   // when the user signs out of your app
```

Turn the SDK on in Cobidesk under Apps > Live Chat > your widget > Mobile app. The widget key is shown there.
If your users attach photos from the camera, add `NSCameraUsageDescription` to your `Info.plist`.

Identity signing, push setup and the full guide: https://cobidesk.com/developers

## License

MIT
