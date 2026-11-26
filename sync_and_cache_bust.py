import os
import shutil
import time

timestamp = int(time.time())
index_path = r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\build\web\index.html'

if os.path.exists(index_path):
    with open(index_path, 'r', encoding='utf-8') as f:
        html = f.read()

    # Add unregister service worker and cache buster
    sw_unregister = """<script>
    if ('serviceWorker' in navigator) {
      navigator.serviceWorker.getRegistrations().then(function(registrations) {
        for(let registration of registrations) {
          registration.unregister();
        }
      });
    }
  </script>
  <script src="flutter_bootstrap.js?t=""" + str(timestamp) + """" async></script>"""

    if '<script src="flutter_bootstrap.js" async></script>' in html:
        html = html.replace('<script src="flutter_bootstrap.js" async></script>', sw_unregister)
        with open(index_path, 'w', encoding='utf-8') as f:
            f.write(html)
        print("Updated index.html with cache buster")

# Sync main.dart to E:\VS\projects\floor_plan
src_main = r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\lib\main.dart'
dst_main = r'E:\VS\projects\floor_plan\lib\main.dart'
shutil.copy2(src_main, dst_main)
print(f"Synced main.dart to {dst_main}")

# Sync build\web to E:\VS\projects\floor_plan\build\web
src_web = r'C:\Users\Artem\.gemini\antigravity\scratch\floor_plan_lab\build\web'
dst_web = r'E:\VS\projects\floor_plan\build\web'
if os.path.exists(dst_web):
    shutil.rmtree(dst_web)
shutil.copytree(src_web, dst_web)
print(f"Synced build/web to {dst_web}")
