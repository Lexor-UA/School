const {
  onDocumentCreated,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");
const { onRequest } = require("firebase-functions/v2/https");
const { initializeApp } = require("firebase-admin/app");
const {
  getFirestore,
  FieldValue,
  Timestamp,
} = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const crypto = require("crypto");

initializeApp();
const db = getFirestore();
const messaging = getMessaging();

const PROJECT_ID = process.env.GCLOUD_PROJECT || "city-swim";
const REGION = "europe-west1";

/**
 * Reads LiqPay credentials exclusively from server-side environment (.env)
 * or server-only Firestore document `payment_secrets/kyiv` (blocked from all clients via firestore.rules).
 */
async function getKyivLiqPayKeys() {
  const envPublic = (process.env.LIQPAY_PUBLIC_KEY || "").trim();
  const envPrivate = (process.env.LIQPAY_PRIVATE_KEY || "").trim();
  if (envPublic && envPrivate) {
    return { publicKey: envPublic, privateKey: envPrivate };
  }

  const secretDoc = await db.collection("payment_secrets").doc("kyiv").get();
  if (secretDoc.exists) {
    const d = secretDoc.data() || {};
    const pub = (d.publicKey || d.public_key || "").trim();
    const priv = (d.privateKey || d.private_key || "").trim();
    if (pub && priv) {
      return { publicKey: pub, privateKey: priv };
    }
  }

  throw new Error(
    "LiqPay keys are not configured on the server (functions/.env or payment_secrets/kyiv)."
  );
}

/**
 * Generates official LiqPay API v3 signature: base64(sha1(private_key + data + private_key))
 */
function createLiqPaySignature(dataBase64, privateKey) {
  return crypto
    .createHash("sha1")
    .update(privateKey + dataBase64 + privateKey, "utf8")
    .digest("base64");
}

/**
 * Encodes LiqPay JSON parameters into base64 `data` and `signature`.
 */
function buildLiqPaySignedPayload(params, privateKey) {
  const jsonStr = JSON.stringify(params);
  const dataBase64 = Buffer.from(jsonStr, "utf8").toString("base64");
  const signature = createLiqPaySignature(dataBase64, privateKey);
  return { data: dataBase64, signature };
}

/**
 * Atomically and idempotently activates the Kyiv subscription and records the payment
 * once LiqPay confirms `status === 'success' | 'sandbox' | 'wait_accept'`.
 */
async function activateKyivOrderAndSubscription(orderId, liqpayPayload) {
  const orderRef = db.collection("liqpay_orders").doc(orderId);

  return db.runTransaction(async (tx) => {
    const orderSnap = await tx.get(orderRef);
    if (!orderSnap.exists) {
      throw new Error(`Order ${orderId} not found in liqpay_orders`);
    }

    const order = orderSnap.data() || {};

    // Strict branch isolation check: LiqPay is exclusively for Kyiv
    if (order.branchId !== "kyiv") {
      throw new Error(
        `Cross-branch security block: LiqPay activation rejected for branch ${order.branchId}`
      );
    }

    // Idempotency guard: if already completed, do not duplicate subscription
    if (order.status === "completed" && order.subscriptionId) {
      return {
        alreadyCompleted: true,
        subscriptionId: order.subscriptionId,
        paymentDocId: order.paymentDocId,
        transactionId: order.transactionId,
        receiptNumber: order.receiptNumber,
      };
    }

    const now = new Date();
    const epoch = now.getTime();
    const suffix6 = String(epoch).slice(-6);
    const suffix5 = String(epoch).slice(-5);

    const rawTxId =
      liqpayPayload.payment_id ||
      liqpayPayload.transaction_id ||
      liqpayPayload.acq_id;
    const transactionId = rawTxId
      ? `TX-KYIV-LIQPAY-${rawTxId}`
      : `TX-KYIV-LIQPAY-${suffix6}`;
    const receiptNumber = order.receiptNumber || `REC-CS-UA-${suffix5}`;
    const paymentDocId =
      order.paymentDocId || `pay_${epoch}_${order.packageId || "kyiv"}`;
    const subId =
      order.subscriptionId || `sub_${epoch}_${orderId.slice(-6)}`;

    const validityDays = Number(order.validityDays) || 30;
    const classesCount = Number(order.classesCount) || 1;
    const amount = Number(order.amount) || 0;
    const expiryDate = new Date(now.getTime() + validityDays * 86400000);
    const ownerName = order.childName || order.clientName || "Клієнт";

    const paymentRef = db.collection("payments").doc(paymentDocId);
    const subRef = db.collection("subscriptions").doc(subId);
    const notifRef = db.collection("notifications").doc();

    tx.set(paymentRef, {
      id: paymentDocId,
      organization_id: order.organizationId || "cityswim",
      organizationId: order.organizationId || "cityswim",
      branch_id: "kyiv",
      branchId: "kyiv",
      client_id: order.clientId,
      clientId: order.clientId,
      client_name: order.clientName,
      clientName: order.clientName,
      child_id: order.childId || null,
      childId: order.childId || null,
      child_name: order.childName || null,
      childName: order.childName || null,
      package_id: order.packageId,
      packageId: order.packageId,
      package_name: order.packageName,
      packageName: order.packageName,
      amount: amount,
      currency: "UAH",
      currency_symbol: "₴",
      currencySymbol: "₴",
      payment_gateway: "LiqPay",
      paymentGateway: "LiqPay",
      status: "completed",
      transaction_id: transactionId,
      transactionId: transactionId,
      receipt_number: receiptNumber,
      receiptNumber: receiptNumber,
      payment_method: liqpayPayload.paytype || "liqpay",
      paymentMethod: liqpayPayload.paytype || "liqpay",
      created_at: Timestamp.fromDate(now),
      createdAt: Timestamp.fromDate(now),
      metadata: {
        classesCount: classesCount,
        validityDays: validityDays,
        isMockPayment: false,
        isTestMode: liqpayPayload.status === "sandbox",
        liqpayOrderId: orderId,
        liqpayStatus: liqpayPayload.status || "success",
        liqpayPaytype: liqpayPayload.paytype || "card",
        senderCardMask: liqpayPayload.sender_card_mask2 || "",
        subscriptionId: subId,
      },
    });

    tx.set(subRef, {
      id: subId,
      userId: order.clientId,
      user_id: order.clientId,
      totalClasses: classesCount,
      remainingClasses: classesCount,
      isActive: true,
      pendingApproval: false,
      serviceName: order.packageName,
      expiryDate: Timestamp.fromDate(expiryDate),
      ownerName: ownerName,
      organizationId: order.organizationId || "cityswim",
      organization_id: order.organizationId || "cityswim",
      branchId: "kyiv",
      branch_id: "kyiv",
      currency: "UAH",
      currencySymbol: "₴",
      paymentMethod: "liqpay",
      paymentDocId: paymentDocId,
      liqpayOrderId: orderId,
      createdAt: FieldValue.serverTimestamp(),
      confirmedAt: FieldValue.serverTimestamp(),
    });

    tx.set(notifRef, {
      userId: order.clientId,
      title: "Оплату прийнято • Абонемент активовано!",
      message: `Онлайн-оплату LiqPay (${amount} ₴) за «${order.packageName}» (${ownerName}) успішно проведено. Бажаємо чудових тренувань!`,
      timestamp: FieldValue.serverTimestamp(),
      icon: "creditCard",
      iconColor: 0xFF10B981,
      type: "payment_confirmed",
      isRead: false,
      branchId: "kyiv",
    });

    tx.update(orderRef, {
      status: "completed",
      liqpayStatus: liqpayPayload.status || "success",
      paymentDocId: paymentDocId,
      subscriptionId: subId,
      transactionId: transactionId,
      receiptNumber: receiptNumber,
      paymentMethod: liqpayPayload.paytype || "liqpay",
      completedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });

    return {
      alreadyCompleted: false,
      subscriptionId: subId,
      paymentDocId: paymentDocId,
      transactionId: transactionId,
      receiptNumber: receiptNumber,
    };
  });
}

/**
 * Queries LiqPay API `https://www.liqpay.ua/api/request` (action: "status")
 * from the server and activates the order if paid.
 */
async function checkAndSyncLiqPayOrderStatus(orderId) {
  const { publicKey, privateKey } = await getKyivLiqPayKeys();
  const { data, signature } = buildLiqPaySignedPayload(
    {
      action: "status",
      version: "3",
      public_key: publicKey,
      order_id: orderId,
    },
    privateKey
  );

  const body = new URLSearchParams({ data, signature }).toString();
  const response = await fetch("https://www.liqpay.ua/api/request", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });

  const result = await response.json();
  const status = String(result.status || "");

  if (
    status === "success" ||
    status === "sandbox" ||
    status === "wait_accept"
  ) {
    await activateKyivOrderAndSubscription(orderId, result);
    return { paid: true, liqpayStatus: status, result };
  }

  const orderRef = db.collection("liqpay_orders").doc(orderId);
  if (status === "failure" || status === "error" || status === "reversed") {
    await orderRef.update({
      status: "failed",
      liqpayStatus: status,
      errorMessage:
        result.err_description || "Оплату відхилено платіжним шлюзом LiqPay",
      updatedAt: FieldValue.serverTimestamp(),
    });
  } else {
    await orderRef.update({
      liqpayStatus: status || "awaiting_payment",
      lastCheckedAt: FieldValue.serverTimestamp(),
    });
  }

  return { paid: false, liqpayStatus: status, result };
}

/**
 * 1. Triggered when a Kyiv client creates a LiqPay order in `liqpay_orders/{orderId}`.
 * Generates the signed LiqPay v3 checkout URL on the server without exposing keys to the client.
 */
exports.onLiqPayOrderCreated = onDocumentCreated(
  {
    document: "liqpay_orders/{orderId}",
    region: REGION,
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const orderId = event.params.orderId;
    const order = snap.data() || {};

    try {
      if (order.branchId !== "kyiv" || order.currency !== "UAH") {
        await snap.ref.update({
          status: "failed",
          errorMessage:
            "LiqPay доступний виключно для філії Київ (валюта UAH ₴).",
          updatedAt: FieldValue.serverTimestamp(),
        });
        return;
      }

      const amount = Number(order.amount);
      if (!amount || amount <= 0) {
        await snap.ref.update({
          status: "failed",
          errorMessage: "Некоректна сума до оплати.",
          updatedAt: FieldValue.serverTimestamp(),
        });
        return;
      }

      const { publicKey, privateKey } = await getKyivLiqPayKeys();
      const ownerLabel = order.childName || order.clientName || "Клієнт";
      const description =
        order.description ||
        `Оплата абонемента: ${order.packageName} (${ownerLabel}) — CitySwim Kyiv`;

      const serverUrl = `https://${REGION}-${PROJECT_ID}.cloudfunctions.net/liqpayWebhook`;
      const resultUrl = `https://${REGION}-${PROJECT_ID}.cloudfunctions.net/liqpayReturnPage?order_id=${encodeURIComponent(
        orderId
      )}`;

      const params = {
        public_key: publicKey,
        version: "3",
        action: "pay",
        amount: amount,
        currency: "UAH",
        description: description,
        order_id: orderId,
        language: order.language === "en" ? "en" : "uk",
        server_url: serverUrl,
        result_url: resultUrl,
      };

      const { data, signature } = buildLiqPaySignedPayload(params, privateKey);
      const checkoutUrl = `https://www.liqpay.ua/api/3/checkout?data=${encodeURIComponent(
        data
      )}&signature=${encodeURIComponent(signature)}`;

      await snap.ref.update({
        status: "ready",
        checkoutUrl: checkoutUrl,
        data: data,
        signature: signature,
        updatedAt: FieldValue.serverTimestamp(),
      });
    } catch (err) {
      console.error(`Error creating LiqPay checkout for ${orderId}:`, err);
      await snap.ref.update({
        status: "failed",
        errorMessage: err.message || "Помилка ініціалізації LiqPay",
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
  }
);

/**
 * 2. Triggered when the client requests an instant status check on `liqpay_orders/{orderId}`
 * (by updating `checkRequestedAt`).
 */
exports.onLiqPayOrderUpdated = onDocumentUpdated(
  {
    document: "liqpay_orders/{orderId}",
    region: REGION,
  },
  async (event) => {
    if (!event.data) return;
    const before = event.data.before.data() || {};
    const after = event.data.after.data() || {};
    const orderId = event.params.orderId;

    if (after.status === "completed") return;

    const beforeCheck = before.checkRequestedAt
      ? before.checkRequestedAt.toMillis?.() || String(before.checkRequestedAt)
      : null;
    const afterCheck = after.checkRequestedAt
      ? after.checkRequestedAt.toMillis?.() || String(after.checkRequestedAt)
      : null;

    if (!afterCheck || beforeCheck === afterCheck) {
      return;
    }

    try {
      await checkAndSyncLiqPayOrderStatus(orderId);
    } catch (err) {
      console.error(`Error checking LiqPay status for ${orderId}:`, err);
    }
  }
);

/**
 * 3. Official server-to-server Webhook (`server_url`) called directly by LiqPay servers.
 * Verifies the cryptographic signature and activates the subscription.
 */
exports.liqpayWebhook = onRequest({ region: REGION }, async (req, res) => {
  if (req.method !== "POST") {
    res.status(405).send("Method Not Allowed");
    return;
  }

  try {
    const data = req.body?.data;
    const signature = req.body?.signature;
    if (!data || !signature) {
      res.status(400).send("Missing data or signature");
      return;
    }

    const { privateKey } = await getKyivLiqPayKeys();
    const expectedSignature = createLiqPaySignature(data, privateKey);

    if (expectedSignature !== signature) {
      console.error("LiqPay webhook signature mismatch!");
      res.status(403).send("Invalid signature");
      return;
    }

    const decodedJson = Buffer.from(data, "base64").toString("utf8");
    const payload = JSON.parse(decodedJson);
    const orderId = payload.order_id;
    const status = String(payload.status || "");

    console.log(
      `LiqPay webhook received for order ${orderId}: status=${status}`
    );

    if (!orderId) {
      res.status(400).send("Missing order_id");
      return;
    }

    if (
      status === "success" ||
      status === "sandbox" ||
      status === "wait_accept"
    ) {
      await activateKyivOrderAndSubscription(orderId, payload);
    } else if (
      status === "failure" ||
      status === "error" ||
      status === "reversed"
    ) {
      await db
        .collection("liqpay_orders")
        .doc(orderId)
        .set(
          {
            status: "failed",
            liqpayStatus: status,
            errorMessage:
              payload.err_description || "Оплату не підтверджено в LiqPay",
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
    }

    res.status(200).send("OK");
  } catch (err) {
    console.error("Error in liqpayWebhook:", err);
    res.status(500).send("Internal Server Error");
  }
});

/**
 * 4. Branded return page (`result_url`) shown after customer finishes paying on LiqPay.
 * Also triggers a server-side status check immediately so the app updates in real time.
 */
exports.liqpayReturnPage = onRequest({ region: REGION }, async (req, res) => {
  const orderId = String(req.query.order_id || req.body?.order_id || "");
  if (orderId) {
    try {
      await checkAndSyncLiqPayOrderStatus(orderId);
    } catch (e) {
      console.error(`Return page status check error for ${orderId}:`, e);
    }
  }

  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.status(200).send(`<!DOCTYPE html>
<html lang="uk">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>CitySwim Kyiv — Оплата</title>
  <style>
    body {
      margin: 0;
      min-height: 100vh;
      display: flex;
      align-items: center;
      justify-content: center;
      background: linear-gradient(160deg, #07192C 0%, #04101D 100%);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      color: #ffffff;
      padding: 24px;
      box-sizing: border-box;
    }
    .card {
      max-width: 400px;
      width: 100%;
      background: rgba(11, 34, 56, 0.92);
      border: 1px solid rgba(0, 229, 255, 0.35);
      border-radius: 24px;
      padding: 32px 24px;
      text-align: center;
      box-shadow: 0 20px 50px rgba(0, 0, 0, 0.5);
    }
    .badge {
      width: 64px;
      height: 64px;
      border-radius: 50%;
      background: rgba(16, 185, 129, 0.18);
      border: 2px solid #10B981;
      display: flex;
      align-items: center;
      justify-content: center;
      margin: 0 auto 18px;
      font-size: 30px;
    }
    h1 {
      font-size: 20px;
      margin: 0 0 10px;
      font-weight: 800;
    }
    p {
      font-size: 14px;
      color: #B0D4EC;
      line-height: 1.5;
      margin: 0 0 24px;
    }
    .hint {
      display: inline-block;
      padding: 12px 20px;
      border-radius: 14px;
      background: linear-gradient(135deg, #0EA5E9, #0284C7);
      color: #ffffff;
      font-weight: 700;
      font-size: 14px;
      text-decoration: none;
    }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge">✓</div>
    <h1>Дякуємо! Дані оплати передано</h1>
    <p>Поверніться у додаток <strong>CitySwim</strong> — ваш абонемент активується автоматично.</p>
    <a class="hint" href="javascript:window.close();">Повернутися в додаток</a>
  </div>
</body>
</html>`);
});

/**
 * 5. Triggers when a new document is created in the 'notifications' collection.
 * Delivers a real native Push Notification via APNs (iOS) and FCM (Android).
 */
exports.sendPushNotificationOnFirestoreCreate = onDocumentCreated(
  {
    document: "notifications/{notificationId}",
    region: REGION,
  },
  async (event) => {
    const snap = event.data;
    if (!snap) {
      console.log("No data associated with the event");
      return;
    }

    const data = snap.data();
    const userId = data.userId;
    const title = data.title || "CitySwim";
    const message = data.message || "";

    if (!userId) {
      console.log("No userId in notification document");
      return;
    }

    try {
      const userDoc = await db.collection("users").doc(userId).get();
      if (!userDoc.exists) {
        console.log(`User ${userId} not found in Firestore`);
        return;
      }

      const userData = userDoc.data();
      const fcmToken = userData?.fcmToken;

      if (!fcmToken) {
        console.log(`No FCM token registered for user ${userId}`);
        return;
      }

      const payload = {
        token: fcmToken,
        notification: {
          title: title,
          body: message,
        },
        data: {
          notificationId: String(event.params.notificationId || ""),
          type: String(data.type || "general"),
          actionType: String(data.actionType || ""),
          dialogId: String(data.dialogId || ""),
          senderId: String(data.senderId || ""),
          branchId: String(data.branchId || ""),
        },
        apns: {
          headers: {
            "apns-priority": "10",
            "apns-push-type": "alert",
          },
          payload: {
            aps: {
              alert: {
                title: title,
                body: message,
              },
              sound: "default",
              badge: 1,
              "content-available": 1,
            },
          },
        },
        android: {
          priority: "high",
          notification: {
            sound: "default",
            channelId: "high_importance_channel",
          },
        },
      };

      const response = await messaging.send(payload);
      console.log(
        `Push notification sent successfully to user ${userId}: ${response}`
      );
    } catch (error) {
      console.error(
        `Error sending push notification to user ${userId}:`,
        error
      );

      if (
        error.code === "messaging/registration-token-not-registered" ||
        error.code === "messaging/invalid-registration-token"
      ) {
        console.log(`Cleaning up invalid token for user ${userId}`);
        await db.collection("users").doc(userId).update({
          fcmToken: null,
          fcmTokenInvalidatedAt: new Date(),
        });
      }
    }
  }
);
