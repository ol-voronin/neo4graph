---
name: verify
description: Use before calling a change done, to check it by really running the code in a cloud session (fresh clone, no secrets, no database).
---

# Перевірка зміни запуском

У хмарній сесії немає `DATABASE_URL` і ключів, тож збирачі, розмітка, `nowcast live` і `web/api` з даними тут не запускаються. Перевіряй те, що змінив, на синтетичних даних, і покажи вивід.

## 1. Базові перевірки
```bash
bash scripts/check.sh          # перший запуск ставить залежності в .venv (~2 хв разом із тестом)
```

## 2. Python: викликай змінену функцію напряму
```bash
PY=$([ -x .venv/bin/python ] && echo .venv/bin/python || echo python3)
$PY -c '
import sys; sys.path.insert(0, "src")
import parse_oblast_daily as P, build_gazetteer as G
t = "📍 Протягом минулої доби ворожих ударів зазнали м. Харків і 3 населених пункти.\nВорог активно застосовував по Харківщині різні види озброєння:\n▪️4 ракети;\n▪️5 БпЛА типу «Герань-2»;\n▪️1 fpv-дрон."
print(P.parse_kharkiv(t))                  # очікується missiles 4, drones 5, fpv 1, settlements_n 3
print(P.parse_kharkiv("Доброго ранку"))    # має бути None: зведення без цифр
print(G.resolve("Кременчук"), G.resolve("Неіснуючеселище"))   # poltavska None
'
```
Для пайплайну прогнозу (`features.py`, `nowcast.py`) — `src/test_oblast_pipeline.py`: додай туди кейс зі своєю зміною, якщо її ще не покрито.

## 3. web/api: виклик хендлера без сервера
```bash
cd web && npm ci
node --input-type=module -e '
const { detect } = await import("./api/search.js");
console.log(detect("12345678"), detect("757/123/24"), detect("Іванов"));   // code case all
const { default: h } = await import("./api/rhetoric.js");
const res = { statusCode: 0, setHeader() {}, end(b) { console.log(this.statusCode, String(b).slice(0, 200)); } };
await h({ url: "/api/rhetoric?group=country", method: "GET", headers: {} }, res);
'
```
Без бази хендлер має відповісти `500 {"error":"connect ECONNREFUSED ..."}` — це очікувана помилка, а не падіння процесу. Чисті функції (розбір запиту, нормалізація) перевіряй так само імпортом. Відповідь із даними — лише на превʼю-адресі Vercel після push гілки.

## 4. Сторінки `web/*.html`
```bash
cd web && python3 -m http.server 8080 >/dev/null 2>&1 & sleep 1
curl -s localhost:8080/index.html | grep -o '<title>[^<]*' | head -1
kill %1
```
Дані на сторінках приходять з `/api/*`, тому локально вони порожні.

У звіті покажи команди й вивід, і що перевірити не вдалося (наприклад, запит до бази).
