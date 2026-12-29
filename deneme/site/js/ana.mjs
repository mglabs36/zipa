// Kabuğun yapması gerekenleri dener, sonucu bilgisayardaki dinleyiciye yollar
import { sayi } from './ek.mjs';
const s = { modul: sayi === 42 };
try { s.fetch = (await (await fetch('/veri.json')).json()).ad === 'şğı'; } catch (e) { s.fetch = String(e); }
try { const r = await fetch('/veri.json', { headers: { Range: 'bytes=0-3' } }); s.parca = r.status === 206 && (await r.text()).length === 4; } catch (e) { s.parca = String(e); }
try { s.yok = (await fetch('/olmayan.png')).status === 404; s.ic = (await (await fetch('/bir/sayfa')).text()).includes('Merhaba'); } catch (e) { s.yok = String(e); }
try { s.disari = !(await (await fetch('/..%2f..%2fInfo.plist')).text()).includes('CFBundle'); } catch { s.disari = true; }
s.onceki = localStorage.getItem('a'); localStorage.setItem('a', 'kaldı');
new Image().src = 'http://127.0.0.1:8099/?' + encodeURIComponent(JSON.stringify(s));
