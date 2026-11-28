import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
svc = '''    <service android:name="ru.kura.tracker.YaProAccessibilityService" android:exported="true"
        android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
      <intent-filter><action android:name="android.accessibilityservice.AccessibilityService"/></intent-filter>
      <meta-data android:name="android.accessibilityservice" android:resource="@xml/accessibility_service_config"/>
    </service>
'''
rcv = '    <receiver android:name="ru.kura.tracker.StopReceiver" android:exported="false"/>\n'
if 'YaProAccessibilityService' not in s:
    s = s.replace('</application>', svc + rcv + '  </application>', 1)
# Шаблон Flutter уже содержит свой <queries> (PROCESS_TEXT), поэтому проверяем именно наш пакет.
# Без этого на Android 11+ Яндекс Про «не виден» и не запускается.
if 'ru.yandex.taximeter' not in s:
    s = s.replace('<application', '''<queries>
        <package android:name="ru.yandex.taximeter"/>
        <intent><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent>
    </queries>
    <application''', 1)
if 'POST_NOTIFICATIONS' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
import re
s = re.sub(r'android:label="[^"]*"', 'android:label="Кура Трекер"', s, count=1)
open(p, 'w', encoding='utf-8').write(s)
