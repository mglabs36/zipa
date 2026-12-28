// Ad Hoc kurulum sayfası: Safari'de "Yükle"ye basınca iPhone uygulamayı kurar (itms-services)
const fs = require('fs'); const V = process.env.VERSION, REPO = process.env.GITHUB_REPOSITORY, [own, name] = REPO.split('/');
const site = `https://${own}.github.io/${name}`, ipa = `https://github.com/${REPO}/releases/download/v${V}/Zipa.ipa`;
fs.mkdirSync('sayfa/kurulum', { recursive: true }); fs.writeFileSync('sayfa/.nojekyll', '');
fs.writeFileSync('sayfa/manifest.plist', `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>items</key><array><dict>
<key>assets</key><array><dict><key>kind</key><string>software-package</string><key>url</key><string>${ipa}</string></dict></array>
<key>metadata</key><dict><key>bundle-identifier</key><string>com.mglabs.zipa</string><key>bundle-version</key><string>${V}</string><key>kind</key><string>software</string><key>title</key><string>Zipa</string></dict>
</dict></array></dict></plist>
`);
// uygulama içi güncelleme bu iki dosyaya bakar
fs.copyFileSync('sayfa/manifest.plist', `sayfa/kurulum/${V}.plist`);
fs.writeFileSync('sayfa/surum.json', JSON.stringify({ v: V, not: fs.readFileSync('YENILIKLER.txt', 'utf8').trim() }));
// Zipa'nın "Telefona kur" düğmesi: iOS bilgi dosyasını buradan, uygulamayı telefonun kendisinden (127.0.0.1) alır
fs.mkdirSync('sayfa/yerel', { recursive: true });
const x = (t) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;');
for (const l of fs.readFileSync('araclar/yerel-kimlikler.txt', 'utf8').split('\n').map((l) => l.trim()).filter((l) => l && !l.startsWith('#'))) {
  const [k, ...ad] = l.split(/\s+/);
  for (const [ek, kok] of [['', 'https://127.0.0.1:8443'], ['-http', 'http://127.0.0.1:8017']])
    fs.writeFileSync(`sayfa/yerel/${k}${ek}.plist`, `<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0"><dict><key>items</key><array><dict><key>assets</key><array><dict><key>kind</key><string>software-package</string><key>url</key><string>${kok}/yerel/uygulama.ipa</string></dict></array><key>metadata</key><dict><key>bundle-identifier</key><string>${k}</string><key>bundle-version</key><string>1.0</string><key>kind</key><string>software</string><key>title</key><string>${x(ad.join(' '))}</string></dict></dict></array></dict></plist>\n`);
}
const link = `itms-services://?action=download-manifest&amp;url=${encodeURIComponent(`${site}/manifest.plist?v=${V}`)}`;
fs.writeFileSync('sayfa/index.html', `<!DOCTYPE html><html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>Zipa</title>
<style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;font:17px/1.5 -apple-system,system-ui,sans-serif;background:#eceef1;color:#1c232c}main{max-width:340px;padding:32px 24px;text-align:center}img{width:96px;height:96px;border-radius:22px}h1{font-size:24px;margin:16px 0 0}p{color:#5b6470;margin:6px 0}a{display:block;margin:24px 0;padding:16px;border-radius:16px;background:#e26817;color:#fff;font-weight:600;text-decoration:none}small{color:#5b6470}@media(prefers-color-scheme:dark){body{background:#131518;color:#f0f2f5}p,small{color:#a5adb8}}</style></head>
<body><main><img src="logo.png" alt=""><h1>Zipa</h1><p>Sürüm ${V}</p><a href="${link}">Yükle</a><small>iPhone'da Safari ile aç. Yalnız kayıtlı telefonlara kurulur. Yükle'ye bastıktan sonra ana ekrana dön, kurulum orada görünür.</small></main></body></html>
`);
// Zipa'dan yayınlanan uygulamaların kurulum sayfası: .../kur/#com.ornek.uygulama
fs.mkdirSync('sayfa/kur', { recursive: true });
fs.writeFileSync('sayfa/kur/index.html', fs.readFileSync('araclar/kur.html', 'utf8').replaceAll('__DEPO__', `${own}/zipa-derle`));
console.log('Kurulum sayfası:', site + '/');
