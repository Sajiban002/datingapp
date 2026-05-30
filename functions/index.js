/**
 * Серверная модерация изображений профиля (avatar/cover/album) через
 * Google Cloud Vision SafeSearch. Триггерится при загрузке файла в Storage.
 *
 * Логика:
 *   • Проверяем только пути users/{uid}/photos/** и users/{uid}/cover/**.
 *   • Cloud Vision SafeSearch анализирует файл прямо из GCS (без скачивания).
 *   • Если контент запрещён (порнография/откровенность/насилие/шок) —
 *       1) удаляем файл из Storage,
 *       2) увеличиваем users/{uid}.nsfwWarns,
 *       3) на 3-м предупреждении баним аккаунт на 48 часов (bannedUntil).
 *
 * Это надёжно: клиент не может обойти проверку, т.к. она выполняется на
 * сервере после фактической загрузки.
 */

const { onObjectFinalized } = require("firebase-functions/v2/storage");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp, FieldValue } = require("firebase-admin/firestore");
const { getStorage } = require("firebase-admin/storage");
const vision = require("@google-cloud/vision");

initializeApp();
const visionClient = new vision.ImageAnnotatorClient();

// Порядок уверенности SafeSearch.
const LIKELIHOOD = {
  UNKNOWN: 0,
  VERY_UNLIKELY: 1,
  UNLIKELY: 2,
  POSSIBLE: 3,
  LIKELY: 4,
  VERY_LIKELY: 5,
};

const NSFW_BAN_THRESHOLD = 3;

exports.moderateProfileImage = onObjectFinalized(
  { region: "us-central1", memory: "512MiB", timeoutSeconds: 60 },
  async (event) => {
    const object = event.data;
    const name = object.name || "";
    const contentType = object.contentType || "";
    const bucketName = object.bucket;

    // Только изображения профиля.
    const match = name.match(/^users\/([^/]+)\/(photos|cover)\//);
    if (!match) return;
    if (!contentType.startsWith("image/")) return;

    const uid = match[1];
    const gcsUri = `gs://${bucketName}/${name}`;

    let safe;
    try {
      const [result] = await visionClient.safeSearchDetection(gcsUri);
      safe = result.safeSearchAnnotation;
    } catch (e) {
      console.error("SafeSearch failed", e);
      return; // при сбое не трогаем файл
    }
    if (!safe) return;

    const lvl = (v) => LIKELIHOOD[v] || 0;
    const adult = lvl(safe.adult);
    const racy = lvl(safe.racy);
    const violence = lvl(safe.violence);
    const medical = lvl(safe.medical);

    const blocked =
      adult >= LIKELIHOOD.POSSIBLE ||
      racy >= LIKELIHOOD.LIKELY ||
      violence >= LIKELIHOOD.LIKELY ||
      medical >= LIKELIHOOD.LIKELY;

    if (!blocked) return;

    console.log(`Blocked NSFW upload from ${uid}: ${name}`, safe);

    // 1) Удаляем запрещённый файл.
    try {
      await getStorage().bucket(bucketName).file(name).delete();
    } catch (e) {
      console.error("delete failed", e);
    }

    // 2/3) Предупреждение + автобан на 3-м.
    const db = getFirestore();
    const ref = db.doc(`users/${uid}`);
    const category =
      adult >= LIKELIHOOD.POSSIBLE ? "adult"
        : racy >= LIKELIHOOD.LIKELY ? "racy"
          : violence >= LIKELIHOOD.LIKELY ? "violence" : "medical";
    try {
      let banned = false;
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref);
        const warns = ((snap.exists && snap.get("nsfwWarns")) || 0) + 1;
        const data = { nsfwWarns: warns };
        if (warns >= NSFW_BAN_THRESHOLD) {
          const until = new Date(Date.now() + 48 * 60 * 60 * 1000);
          data.bannedUntil = Timestamp.fromDate(until);
          data.banReason =
            "Повторные попытки загрузить запрещённые изображения";
          data.nsfwWarns = 0;
          // Чистим запрещённую аватарку/обложку, чтобы не висела ссылка.
          if (match[2] === "cover") data.coverImageUrl = "";
          banned = true;
        }
        tx.set(ref, data, { merge: true });
      });

      // Журнал для админ-панели.
      await db.collection("moderation_logs").add({
        uid,
        source: "server",
        category,
        reason: "SafeSearch заблокировал изображение",
        path: name,
        banned,
        createdAt: FieldValue.serverTimestamp(),
      });

      // Уведомление пользователю.
      await db.collection("notifications").add({
        userId: uid,
        kind: "nsfw_warning",
        title: "Spark",
        body: "Фото не прошло модерацию и было удалено. Повторные нарушения " +
          "приведут к блокировке аккаунта на 48 часов.",
        read: false,
        createdAt: FieldValue.serverTimestamp(),
      });
    } catch (e) {
      console.error("warn/ban update failed", e);
    }
  }
);
