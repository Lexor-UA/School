const {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const { onRequest } = require("firebase-functions/v2/https");
const { initializeApp } = require("firebase-admin/app");
const {
  getFirestore,
  FieldValue,
  Timestamp,
} = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { getAuth } = require("firebase-admin/auth");
const crypto = require("crypto");
const { authGateway, authTestHelpers } = require("./auth_gateway");

initializeApp();
const db = getFirestore();
const messaging = getMessaging();
const adminAuth = getAuth();

const PROJECT_ID = process.env.GCLOUD_PROJECT || "city-swim";
const REGION = "europe-west1";
const CORS_ALLOWLIST = [
  "https://cityswim.app",
  "https://www.cityswim.app",
  "https://city-swim.web.app",
  "https://city-swim.firebaseapp.com",
  /^https?:\/\/localhost(:\d+)?$/,
  /^https?:\/\/127\.0\.0\.1(:\d+)?$/,
];

function constantTimeStringEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string") return false;
  const bufA = Buffer.from(a, "utf8");
  const bufB = Buffer.from(b, "utf8");
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

function buildServerOrderTargetIds(orderId) {
  const safeOrderSlug =
    String(orderId || "")
      .replace(/[^A-Za-z0-9_-]/g, "")
      .slice(-48) || crypto.randomBytes(8).toString("hex");
  return {
    paymentDocId: `pay_lq_${safeOrderSlug}`,
    subId: `sub_lq_${safeOrderSlug}`,
  };
}

/**
 * Authoritative server-side catalog of paid Kyiv subscription packages (UAH ₴).
 * Must stay synchronized with `SubscriptionPackageCatalog.kyivPackages` in Flutter.
 */
const KYIV_PACKAGE_CATALOG = Object.freeze({
  kyiv_single: {
    id: "kyiv_single",
    name: "Разове заняття",
    price: 450,
    classes: 1,
    validityDays: 30,
  },
  kyiv_month_4: {
    id: "kyiv_month_4",
    name: "4 заняття на місяць",
    price: 1600,
    classes: 4,
    validityDays: 30,
  },
  kyiv_month_8: {
    id: "kyiv_month_8",
    name: "8 занять на місяць",
    price: 3000,
    classes: 8,
    validityDays: 30,
  },
  kyiv_month_12: {
    id: "kyiv_month_12",
    name: "12 занять на місяць",
    price: 4200,
    classes: 12,
    validityDays: 30,
  },
  kyiv_individual: {
    id: "kyiv_individual",
    name: "Індивідуальне заняття",
    price: 800,
    classes: 1,
    validityDays: 30,
  },
  kyiv_child_6_8_4: {
    id: "kyiv_child_6_8_4",
    name: "Дитячий абонемент 6-8 років (4 тренування)",
    price: 1200,
    classes: 4,
    validityDays: 30,
  },
  kyiv_child_6_8_8: {
    id: "kyiv_child_6_8_8",
    name: "Дитячий абонемент 6-8 років (8 тренувань)",
    price: 1900,
    classes: 8,
    validityDays: 30,
  },
  kyiv_child_6_8_12: {
    id: "kyiv_child_6_8_12",
    name: "Дитячий абонемент 6-8 років (12 тренувань)",
    price: 2600,
    classes: 12,
    validityDays: 30,
  },
  kyiv_child_6_8_single: {
    id: "kyiv_child_6_8_single",
    name: "Разове дитяче тренування 6-8 років",
    price: 500,
    classes: 1,
    validityDays: 365,
  },
  kyiv_child_9_15_4: {
    id: "kyiv_child_9_15_4",
    name: "Дитячий абонемент 9-15 років (4 тренування)",
    price: 1200,
    classes: 4,
    validityDays: 30,
  },
  kyiv_child_9_15_8: {
    id: "kyiv_child_9_15_8",
    name: "Дитячий абонемент 9-15 років (8 тренувань)",
    price: 1900,
    classes: 8,
    validityDays: 30,
  },
  kyiv_child_9_15_12: {
    id: "kyiv_child_9_15_12",
    name: "Дитячий абонемент 9-15 років (12 тренувань)",
    price: 2600,
    classes: 12,
    validityDays: 30,
  },
  kyiv_child_9_15_single: {
    id: "kyiv_child_9_15_single",
    name: "Разове дитяче тренування 9-15 років",
    price: 500,
    classes: 1,
    validityDays: 365,
  },
  kyiv_adult_single: {
    id: "kyiv_adult_single",
    name: "Разове відвідування (Доросла група)",
    price: 600,
    classes: 1,
    validityDays: 365,
  },
  kyiv_adult_4: {
    id: "kyiv_adult_4",
    name: "Абонемент на 4 тренування (Доросла група)",
    price: 1600,
    classes: 4,
    validityDays: 30,
  },
  kyiv_adult_8: {
    id: "kyiv_adult_8",
    name: "Абонемент на 8 тренувань (Доросла група)",
    price: 2900,
    classes: 8,
    validityDays: 30,
  },
  kyiv_indiv_4: {
    id: "kyiv_indiv_4",
    name: "Дитячий індивідуальний абонемент (4 тренування)",
    price: 2200,
    classes: 4,
    validityDays: 30,
  },
  kyiv_indiv_8: {
    id: "kyiv_indiv_8",
    name: "Дитячий індивідуальний абонемент (8 тренувань)",
    price: 4000,
    classes: 8,
    validityDays: 30,
  },
  kyiv_indiv_single: {
    id: "kyiv_indiv_single",
    name: "Разове індивідуальне тренування (діти)",
    price: 650,
    classes: 1,
    validityDays: 365,
  },
  kyiv_split_8: {
    id: "kyiv_split_8",
    name: "Спліт-абонемент на 8 занять (2 особи)",
    price: 3400,
    classes: 8,
    validityDays: 30,
  },
  kyiv_split_single: {
    id: "kyiv_split_single",
    name: "Разове спліт-тренування (2 особи)",
    price: 900,
    classes: 1,
    validityDays: 365,
  },
});

function isSandboxAllowed(publicKey) {
  return (
    String(publicKey || "").trim().startsWith("sandbox_") ||
    process.env.LIQPAY_ALLOW_SANDBOX === "true"
  );
}

/**
 * Pure server-side pricing calculator mirroring `SubscriptionDiscount.findBestDiscount`.
 */
function computeVerifiedKyivOrderPricing({
  packageId,
  packageName,
  discounts = [],
  ownerCandidates = [],
  dynamicPackage = null,
}) {
  let pkg = null;
  if (dynamicPackage && typeof dynamicPackage === "object") {
    const dynBranch = String(dynamicPackage.branchId || "kyiv").trim();
    const dynPrice = Math.round(Number(dynamicPackage.priceNum ?? dynamicPackage.price));
    const dynClasses = Math.round(Number(dynamicPackage.classes) || 1);
    const dynValidity = Math.round(Number(dynamicPackage.validityDays) || 30);
    if (
      dynBranch === "kyiv" &&
      dynamicPackage.isActive !== false &&
      Number.isFinite(dynPrice) &&
      dynPrice > 0 &&
      Number.isFinite(dynClasses) &&
      dynClasses >= 1 &&
      Number.isFinite(dynValidity) &&
      dynValidity >= 1
    ) {
      pkg = {
        id: String(dynamicPackage.id || packageId || "").trim(),
        name: String(dynamicPackage.name || packageName || "").trim(),
        price: dynPrice,
        classes: dynClasses,
        validityDays: dynValidity,
      };
    } else if (dynamicPackage.isActive === false || dynPrice <= 0) {
      throw new Error(
        `Невідомий або недоступний для онлайн-оплати тарифний пакет (${packageId || packageName || "empty"}).`
      );
    }
  }
  if (!pkg) {
    pkg = packageId ? KYIV_PACKAGE_CATALOG[String(packageId).trim()] : null;
  }
  if (!pkg && packageName) {
    const normalizedName = String(packageName).trim().toLowerCase();
    pkg =
      Object.values(KYIV_PACKAGE_CATALOG).find(
        (item) => item.name.trim().toLowerCase() === normalizedName
      ) || null;
  }

  if (!pkg || !(pkg.price > 0)) {
    throw new Error(
      `Невідомий або недоступний для онлайн-оплати тарифний пакет (${packageId || packageName || "empty"}).`
    );
  }

  const normalizedService = pkg.name.trim().toLowerCase();
  const normalizedOwners = ownerCandidates
    .filter((v) => typeof v === "string" && v.trim().length > 0)
    .map((v) => v.trim().toLowerCase());

  let finalPrice = pkg.price;
  if (Array.isArray(discounts)) {
    for (const raw of discounts) {
      if (!raw || typeof raw !== "object") continue;
      const serviceTarget = String(raw.serviceName || "all").trim().toLowerCase();
      const memberTarget = String(raw.targetMember || "all").trim().toLowerCase();
      const discountType = String(raw.discountType || "fixedPrice").trim();

      const matchesService =
        serviceTarget === "all" || serviceTarget === normalizedService;
      const matchesMember =
        memberTarget === "all" || normalizedOwners.includes(memberTarget);

      if (!matchesService || !matchesMember) continue;

      let candidatePrice = pkg.price;
      if (discountType === "fixedPrice") {
        const hasExplicitPrice =
          raw.discountedPrice !== undefined &&
          raw.discountedPrice !== null &&
          String(raw.discountedPrice).trim() !== "";
        const discountedPrice = hasExplicitPrice
          ? Math.round(Number(raw.discountedPrice))
          : NaN;
        if (
          Number.isFinite(discountedPrice) &&
          discountedPrice >= 0 &&
          discountedPrice < pkg.price
        ) {
          candidatePrice = discountedPrice;
        }
      } else {
        const percent = Number(raw.discountPercent) || 0;
        if (percent > 0 && percent <= 100) {
          candidatePrice = Math.max(
            0,
            Math.round((pkg.price * (100 - percent)) / 100)
          );
        }
      }

      if (candidatePrice >= 0 && candidatePrice < finalPrice) {
        finalPrice = candidatePrice;
      }
    }
  }

  return {
    packageId: pkg.id,
    packageName: pkg.name,
    basePrice: pkg.price,
    amount: finalPrice,
    classesCount: pkg.classes,
    validityDays: pkg.validityDays,
  };
}

/**
 * Loads personal/family discounts from Firestore `users` (write-protected from clients)
 * and returns authoritative pricing & class metadata for a Kyiv LiqPay order.
 */
async function resolveServerVerifiedKyivOrder(order) {
  const discounts = [];
  const ownerCandidates = [order.childName, order.clientName];
  const visitedUserIds = new Set();

  if (order.clientId) {
    const clientUid = String(order.clientId);
    visitedUserIds.add(clientUid);
    const clientSnap = await db.collection("users").doc(clientUid).get();
    let familyId = "";
    if (clientSnap.exists) {
      const clientData = clientSnap.data() || {};
      if (clientData.name) ownerCandidates.push(clientData.name);
      if (Array.isArray(clientData.subscriptionDiscounts)) {
        discounts.push(...clientData.subscriptionDiscounts);
      }
      if (typeof clientData.familyId === "string") {
        familyId = clientData.familyId.trim();
      }
    }

    const partnerUserIds = new Set();
    if (familyId) {
      const famUsersSnap = await db
        .collection("users")
        .where("familyId", "==", familyId)
        .get();
      for (const doc of famUsersSnap.docs) {
        if (!visitedUserIds.has(doc.id)) partnerUserIds.add(doc.id);
      }
    }

    const familiesSnap = await db
      .collection("families")
      .where("parentIds", "array-contains", clientUid)
      .get();
    for (const famDoc of familiesSnap.docs) {
      const famData = famDoc.data() || {};
      if (Array.isArray(famData.parentIds)) {
        for (const pid of famData.parentIds) {
          const pidStr = String(pid || "").trim();
          if (pidStr && !visitedUserIds.has(pidStr)) {
            partnerUserIds.add(pidStr);
          }
        }
      }
      if (famData.parentNames && typeof famData.parentNames === "object") {
        for (const nameVal of Object.values(famData.parentNames)) {
          if (typeof nameVal === "string" && nameVal.trim()) {
            ownerCandidates.push(nameVal.trim());
          }
        }
      }
    }

    for (const partnerUid of partnerUserIds) {
      visitedUserIds.add(partnerUid);
      const pSnap = await db.collection("users").doc(partnerUid).get();
      if (!pSnap.exists) continue;
      const pData = pSnap.data() || {};
      if (pData.name) ownerCandidates.push(pData.name);
      if (Array.isArray(pData.subscriptionDiscounts)) {
        discounts.push(...pData.subscriptionDiscounts);
      }
    }
  }

  let dynamicPackage = null;
  const requestedPkgId = String(order.packageId || "").trim();
  const requestedPkgName = String(order.packageName || "").trim().toLowerCase();
  if (requestedPkgId) {
    const pkgSnap = await db.collection("subscription_packages").doc(requestedPkgId).get();
    if (pkgSnap.exists) {
      dynamicPackage = { id: pkgSnap.id, ...pkgSnap.data() };
    }
  }
  if (!dynamicPackage && requestedPkgName) {
    const branchPkgsSnap = await db
      .collection("subscription_packages")
      .where("branchId", "==", "kyiv")
      .get();
    for (const pDoc of branchPkgsSnap.docs) {
      const pData = pDoc.data() || {};
      const baseName = String(pData.name || "").trim().toLowerCase();
      const locValues =
        pData.localizedNames && typeof pData.localizedNames === "object"
          ? Object.values(pData.localizedNames).map((v) => String(v || "").trim().toLowerCase())
          : [];
      if (baseName === requestedPkgName || locValues.includes(requestedPkgName)) {
        dynamicPackage = { id: pDoc.id, ...pData };
        break;
      }
    }
  }

  return computeVerifiedKyivOrderPricing({
    packageId: order.packageId,
    packageName: order.packageName,
    discounts,
    ownerCandidates,
    dynamicPackage,
  });
}

/**
 * Validates that LiqPay's callback/status payload settled the full expected UAH amount
 * and respects sandbox mode restrictions.
 */
function validateLiqPaySettlementPayload({
  order,
  liqpayPayload,
  allowSandbox = false,
}) {
  const status = String(liqpayPayload?.status || "");
  if (status === "sandbox" && !allowSandbox) {
    return {
      ok: false,
      code: "sandbox_rejected",
      errorMessage:
        "Тестовий платіж (sandbox) відхилено для бойового ключа LiqPay.",
    };
  }
  if (status !== "success" && status !== "sandbox") {
    return {
      ok: false,
      code: "not_settled",
      errorMessage: `Платіж ще не завершено фінальним списанням (status=${status}).`,
    };
  }

  const expectedAmount = Number(order?.serverVerifiedAmount ?? order?.amount);
  const paidAmount = Number(liqpayPayload?.amount);
  const paidCurrency = String(liqpayPayload?.currency || "").trim().toUpperCase();

  if (
    !Number.isFinite(expectedAmount) ||
    expectedAmount <= 0 ||
    !Number.isFinite(paidAmount) ||
    paidAmount + 0.01 < expectedAmount ||
    paidCurrency !== "UAH"
  ) {
    return {
      ok: false,
      code: "amount_or_currency_mismatch",
      errorMessage:
        "Сума або валюта платежу LiqPay не відповідає вартості тарифного пакета.",
    };
  }

  return { ok: true, expectedAmount, paidAmount, paidCurrency };
}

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
 * once LiqPay confirms final settlement (`status === 'success'`, or `'sandbox'` when allowed).
 */
async function activateKyivOrderAndSubscription(
  orderId,
  liqpayPayload,
  options = {}
) {
  const allowSandbox = Boolean(options.allowSandbox);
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

    const validation = validateLiqPaySettlementPayload({
      order,
      liqpayPayload,
      allowSandbox,
    });
    if (!validation.ok) {
      tx.update(orderRef, {
        status: "failed",
        liqpayStatus: validation.code || String(liqpayPayload?.status || "failed"),
        errorMessage: validation.errorMessage,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return {
        alreadyCompleted: false,
        rejected: true,
        reason: validation.code,
      };
    }

    const catalogPkg = order.packageId
      ? KYIV_PACKAGE_CATALOG[String(order.packageId).trim()]
      : null;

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
    // Ignore client-supplied paymentDocId/subscriptionId to prevent doc-overwrite injection
    const { paymentDocId, subId } = buildServerOrderTargetIds(orderId);

    const validityDays =
      Number(order.validityDays) > 0
        ? Number(order.validityDays)
        : catalogPkg
          ? catalogPkg.validityDays
          : 30;
    const classesCount =
      Number(order.classesCount) > 0
        ? Number(order.classesCount)
        : catalogPkg
          ? catalogPkg.classes
          : 1;
    const packageName =
      (typeof order.packageName === "string" && order.packageName.trim()) ||
      (catalogPkg ? catalogPkg.name : "Абонемент");
    const amount = validation.expectedAmount;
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
      package_id: catalogPkg ? catalogPkg.id : order.packageId,
      packageId: catalogPkg ? catalogPkg.id : order.packageId,
      package_name: packageName,
      packageName: packageName,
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
        liqpayPaidAmount: validation.paidAmount,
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
      serviceName: packageName,
      validityDays: validityDays,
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
      message: `Онлайн-оплату LiqPay (${amount} ₴) за «${packageName}» (${ownerName}) успішно проведено. Бажаємо чудових тренувань!`,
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
      amount: amount,
      serverVerifiedAmount: amount,
      classesCount: classesCount,
      validityDays: validityDays,
      packageName: packageName,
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
      rejected: false,
      subscriptionId: subId,
      paymentDocId: paymentDocId,
      transactionId: transactionId,
      receiptNumber: receiptNumber,
    };
  });
}

/**
 * Atomically deactivates an already-issued subscription and marks payment/order reversed
 * if LiqPay reports `status === 'reversed'` (chargeback / refund).
 */
async function reverseKyivOrderAndSubscription(orderId, liqpayPayload) {
  const orderRef = db.collection("liqpay_orders").doc(orderId);
  return db.runTransaction(async (tx) => {
    const orderSnap = await tx.get(orderRef);
    if (!orderSnap.exists) return;

    const order = orderSnap.data() || {};
    const targetIds = buildServerOrderTargetIds(orderId);
    const resolvedSubId =
      order.status === "completed" && typeof order.subscriptionId === "string"
        ? order.subscriptionId
        : targetIds.subId;
    const resolvedPayId =
      order.status === "completed" && typeof order.paymentDocId === "string"
        ? order.paymentDocId
        : targetIds.paymentDocId;
    const subRef =
      order.status === "completed" && resolvedSubId
        ? db.collection("subscriptions").doc(resolvedSubId)
        : null;
    const payRef =
      order.status === "completed" && resolvedPayId
        ? db.collection("payments").doc(resolvedPayId)
        : null;

    const subSnap = subRef ? await tx.get(subRef) : null;
    const paySnap = payRef ? await tx.get(payRef) : null;

    if (subSnap && subSnap.exists) {
      tx.update(subRef, {
        isActive: false,
        reversedAt: FieldValue.serverTimestamp(),
      });
    }
    if (paySnap && paySnap.exists) {
      tx.update(payRef, {
        status: "reversed",
        reversedAt: FieldValue.serverTimestamp(),
      });
    }

    tx.update(orderRef, {
      status: "reversed",
      liqpayStatus: "reversed",
      errorMessage:
        liqpayPayload?.err_description ||
        "Платіж повернуто або скасовано банком (reversed).",
      reversedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
}

/**
 * Queries LiqPay API `https://www.liqpay.ua/api/request` (action: "status")
 * from the server and activates the order only on verified final settlement.
 */
async function checkAndSyncLiqPayOrderStatus(orderId) {
  const { publicKey, privateKey } = await getKyivLiqPayKeys();
  const allowSandbox = isSandboxAllowed(publicKey);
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

  if (status === "success" || status === "sandbox") {
    const outcome = await activateKyivOrderAndSubscription(orderId, result, {
      allowSandbox,
    });
    return { paid: !outcome.rejected, liqpayStatus: status, result };
  }

  const orderRef = db.collection("liqpay_orders").doc(orderId);
  if (status === "wait_accept") {
    await orderRef.update({
      status: "processing_accept",
      liqpayStatus: "wait_accept",
      lastCheckedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    return { paid: false, liqpayStatus: status, result };
  }

  if (status === "reversed") {
    await reverseKyivOrderAndSubscription(orderId, result);
    return { paid: false, liqpayStatus: status, result };
  }

  if (status === "failure" || status === "error") {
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
 * Computes authoritative server-side price & class count from `KYIV_PACKAGE_CATALOG` + `users.subscriptionDiscounts`
 * and generates the signed LiqPay v3 checkout URL without trusting client-submitted `amount` or `classesCount`.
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

      const verified = await resolveServerVerifiedKyivOrder(order);
      const ownerLabel = order.childName || order.clientName || "Клієнт";

      // Server-verified 100% personal/family discount (amount === 0):
      // LiqPay API rejects amount <= 0, so settle complimentary subscription directly via Admin SDK.
      if (verified.amount === 0) {
        const now = new Date();
        const epoch = now.getTime();
        const suffix6 = String(epoch).slice(-6);
        const suffix5 = String(epoch).slice(-5);
        const transactionId = `TX-KYIV-PROMO100-${suffix6}`;
        const receiptNumber = order.receiptNumber || `REC-CS-UA-${suffix5}`;
        const { paymentDocId, subId } = buildServerOrderTargetIds(orderId);
        const expiryDate = new Date(
          now.getTime() + verified.validityDays * 86400000
        );

        await db.runTransaction(async (tx) => {
          const freshSnap = await tx.get(snap.ref);
          if (!freshSnap.exists) return;
          const freshOrder = freshSnap.data() || {};
          if (freshOrder.status === "completed") return;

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
            package_id: verified.packageId,
            packageId: verified.packageId,
            package_name: verified.packageName,
            packageName: verified.packageName,
            amount: 0,
            currency: "UAH",
            currency_symbol: "₴",
            currencySymbol: "₴",
            payment_gateway: "PromoDiscount100",
            paymentGateway: "PromoDiscount100",
            status: "completed",
            transaction_id: transactionId,
            transactionId: transactionId,
            receipt_number: receiptNumber,
            receiptNumber: receiptNumber,
            payment_method: "discount_100",
            paymentMethod: "discount_100",
            created_at: Timestamp.fromDate(now),
            createdAt: Timestamp.fromDate(now),
            timestamp: Timestamp.fromDate(now),
            metadata: {
              classesCount: verified.classesCount,
              validityDays: verified.validityDays,
              isMockPayment: false,
              isTestMode: false,
              liqpayOrderId: orderId,
              liqpayStatus: "complimentary_100_discount",
              basePrice: verified.basePrice,
              subscriptionId: subId,
            },
          });

          tx.set(subRef, {
            id: subId,
            userId: order.clientId,
            user_id: order.clientId,
            totalClasses: verified.classesCount,
            remainingClasses: verified.classesCount,
            isActive: true,
            pendingApproval: false,
            serviceName: verified.packageName,
            validityDays: verified.validityDays,
            expiryDate: Timestamp.fromDate(expiryDate),
            ownerName: ownerLabel,
            organizationId: order.organizationId || "cityswim",
            organization_id: order.organizationId || "cityswim",
            branchId: "kyiv",
            branch_id: "kyiv",
            currency: "UAH",
            currencySymbol: "₴",
            paymentMethod: "discount_100",
            paymentDocId: paymentDocId,
            liqpayOrderId: orderId,
            createdAt: FieldValue.serverTimestamp(),
            confirmedAt: FieldValue.serverTimestamp(),
          });

          tx.set(notifRef, {
            userId: order.clientId,
            title: "Пільговий абонемент активовано!",
            message: `Персональну 100% знижку застосовано для «${verified.packageName}» (${ownerLabel}). Бажаємо чудових тренувань!`,
            timestamp: FieldValue.serverTimestamp(),
            icon: "creditCard",
            iconColor: 0xFF10B981,
            type: "payment_confirmed",
            isRead: false,
            branchId: "kyiv",
          });

          tx.update(snap.ref, {
            status: "completed",
            liqpayStatus: "complimentary_100_discount",
            packageId: verified.packageId,
            packageName: verified.packageName,
            amount: 0,
            serverVerifiedAmount: 0,
            basePrice: verified.basePrice,
            classesCount: verified.classesCount,
            validityDays: verified.validityDays,
            paymentDocId: paymentDocId,
            subscriptionId: subId,
            transactionId: transactionId,
            receiptNumber: receiptNumber,
            paymentMethod: "discount_100",
            completedAt: FieldValue.serverTimestamp(),
            updatedAt: FieldValue.serverTimestamp(),
          });
        });
        return;
      }

      const { publicKey, privateKey } = await getKyivLiqPayKeys();
      const description = `Оплата абонемента: ${verified.packageName} (${ownerLabel}) — CitySwim Kyiv`;

      const serverUrl = `https://${REGION}-${PROJECT_ID}.cloudfunctions.net/liqpayWebhook`;
      const resultUrl = `https://${REGION}-${PROJECT_ID}.cloudfunctions.net/liqpayReturnPage?order_id=${encodeURIComponent(
        orderId
      )}`;

      const params = {
        public_key: publicKey,
        version: "3",
        action: "pay",
        amount: verified.amount,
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
        packageId: verified.packageId,
        packageName: verified.packageName,
        amount: verified.amount,
        serverVerifiedAmount: verified.amount,
        basePrice: verified.basePrice,
        classesCount: verified.classesCount,
        validityDays: verified.validityDays,
        description: description,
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

    const { publicKey, privateKey } = await getKyivLiqPayKeys();
    const allowSandbox = isSandboxAllowed(publicKey);
    const expectedSignature = createLiqPaySignature(data, privateKey);

    if (!constantTimeStringEqual(expectedSignature, String(signature))) {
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

    if (status === "success" || status === "sandbox") {
      await activateKyivOrderAndSubscription(orderId, payload, { allowSandbox });
    } else if (status === "wait_accept") {
      await db
        .collection("liqpay_orders")
        .doc(orderId)
        .set(
          {
            status: "processing_accept",
            liqpayStatus: "wait_accept",
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
    } else if (status === "reversed") {
      await reverseKyivOrderAndSubscription(orderId, payload);
    } else if (status === "failure" || status === "error") {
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
 * Resolves localized strings for the LiqPay return HTML page (`uk`, `en`, `de`, `ru`).
 */
function getLiqPayReturnPageI18n(rawLang) {
  const code = String(rawLang || "uk").trim().toLowerCase().slice(0, 2);
  if (code === "en") {
    return {
      lang: "en",
      pageTitle: "CitySwim — Payment",
      heading: "Thank you! Payment submitted",
      body: "Return to the <strong>CitySwim</strong> app — your subscription will activate automatically.",
      cta: "Return to CitySwim",
    };
  }
  if (code === "de") {
    return {
      lang: "de",
      pageTitle: "CitySwim — Zahlung",
      heading: "Vielen Dank! Zahlungsdaten übermittelt",
      body: "Kehren Sie zur <strong>CitySwim</strong>-App zurück — Ihr Abonnement wird automatisch aktiviert.",
      cta: "Zurück zur App",
    };
  }
  if (code === "ru") {
    return {
      lang: "ru",
      pageTitle: "CitySwim — Оплата",
      heading: "Спасибо! Данные оплаты переданы",
      body: "Вернитесь в приложение <strong>CitySwim</strong> — ваш абонемент активируется автоматически.",
      cta: "Вернуться в приложение",
    };
  }
  return {
    lang: "uk",
    pageTitle: "CitySwim — Оплата",
    heading: "Дякуємо! Дані оплати передано",
    body: "Поверніться у додаток <strong>CitySwim</strong> — ваш абонемент активується автоматично.",
    cta: "Повернутися в додаток",
  };
}

/**
 * Extracts all unique non-empty FCM tokens registered for a user (`fcmTokens[]` + legacy `fcmToken`).
 */
function collectUserFcmTokens(userData) {
  const tokens = new Set();
  if (!userData || typeof userData !== "object") return [];
  if (Array.isArray(userData.fcmTokens)) {
    for (const raw of userData.fcmTokens) {
      const cleaned = typeof raw === "string" ? raw.trim() : "";
      if (cleaned) tokens.add(cleaned);
    }
  }
  if (typeof userData.fcmToken === "string" && userData.fcmToken.trim()) {
    tokens.add(userData.fcmToken.trim());
  }
  return Array.from(tokens);
}

/**
 * 4. Branded return page (`result_url`) shown after customer finishes paying on LiqPay.
 * Also triggers a server-side status check immediately so the app updates in real time.
 */
exports.liqpayReturnPage = onRequest({ region: REGION }, async (req, res) => {
  const rawOrderId = String(req.query.order_id || req.body?.order_id || "").trim();
  const orderId = /^[A-Za-z0-9_-]{6,100}$/.test(rawOrderId) ? rawOrderId : "";
  let resolvedLang = String(
    req.query.lang || req.headers["accept-language"] || "uk"
  );
  if (orderId) {
    try {
      const orderSnap = await db.collection("liqpay_orders").doc(orderId).get();
      if (orderSnap.exists) {
        if (orderSnap.data()?.language) {
          resolvedLang = String(orderSnap.data().language);
        }
        if (orderSnap.data()?.status !== "completed") {
          await checkAndSyncLiqPayOrderStatus(orderId);
        }
      }
    } catch (e) {
      console.error(`Return page status check error for ${orderId}:`, e);
    }
  }

  const copy = getLiqPayReturnPageI18n(resolvedLang);
  const deepLinkHref = `cityswim://payment/return${
    orderId ? `?order_id=${encodeURIComponent(orderId)}` : ""
  }`;

  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.status(200).send(`<!DOCTYPE html>
<html lang="${copy.lang}">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${copy.pageTitle}</title>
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
    <h1>${copy.heading}</h1>
    <p>${copy.body}</p>
    <a class="hint" href="${deepLinkHref}" onclick="setTimeout(function(){ window.close(); }, 350);">${copy.cta}</a>
  </div>
</body>
</html>`);
});

/**
 * 5. Triggers when a new document is created in the 'notifications' collection.
 * Delivers native Push Notifications across all active devices (`fcmTokens` + `fcmToken`)
 * via APNs (iOS), FCM (`high_importance_channel` on Android), and Web Push.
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

      const userData = userDoc.data() || {};
      const tokens = collectUserFcmTokens(userData);

      if (tokens.length === 0) {
        console.log(`No FCM tokens registered for user ${userId}`);
        return;
      }

      const deadTokens = [];
      for (const token of tokens) {
        const payload = {
          token: token,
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
            route: String(data.route || ""),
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

        try {
          const response = await messaging.send(payload);
          console.log(
            `Push notification sent successfully to user ${userId}: ${response}`
          );
        } catch (sendErr) {
          console.error(
            `Error sending push notification to token of user ${userId}:`,
            sendErr
          );
          if (
            sendErr.code === "messaging/registration-token-not-registered" ||
            sendErr.code === "messaging/invalid-registration-token"
          ) {
            deadTokens.push(token);
          }
        }
      }

      if (deadTokens.length > 0) {
        const cleanupUpdates = {
          fcmTokens: FieldValue.arrayRemove(deadTokens),
          fcmTokenInvalidatedAt: new Date(),
        };
        if (
          typeof userData.fcmToken === "string" &&
          deadTokens.includes(userData.fcmToken.trim())
        ) {
          cleanupUpdates.fcmToken = null;
        }
        await db.collection("users").doc(userId).update(cleanupUpdates);
      }
    } catch (error) {
      console.error(
        `Error processing push notification for user ${userId}:`,
        error
      );
    }
  }
);

exports.authGateway = authGateway;

/**
 * 5b. Server-side push notification emitter for client-sent chat messages.
 * Replaces direct cross-user `/notifications` writes from parent clients.
 */
exports.onChatMessagePushNotify = onDocumentCreated(
  {
    document: "chats/{chatId}/messages/{messageId}",
    region: REGION,
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const msg = snap.data() || {};
    const senderRole = String(msg.senderRole || "").trim().toLowerCase();
    // Staff messages write their notification directly inside their authorized batch
    if (senderRole === "admin" || senderRole === "coach") {
      return;
    }

    const chatId = String(event.params.chatId || "").trim();
    const messageId = String(event.params.messageId || "").trim();
    if (!chatId || !messageId) return;

    const chatSnap = await db.collection("chats").doc(chatId).get();
    const chatData = chatSnap.exists ? chatSnap.data() || {} : {};
    const dialogType = String(chatData.type || "support").trim().toLowerCase();
    const branchId = String(chatData.branchId || msg.branchId || "kyiv")
      .trim()
      .toLowerCase();

    let targetUserId = "";
    let notifActionType = "chat";
    let notifTitle = "CitySwim";
    const senderName = String(
      msg.senderName || chatData.clientName || "Клієнт"
    ).trim();

    if (dialogType === "coach_client") {
      targetUserId = String(chatData.coachId || "").trim();
      notifActionType = "coach_chat";
      notifTitle = `Повідомлення від ${senderName}`;
    } else {
      targetUserId =
        !branchId || branchId === "kyiv" ? "admin" : `admin_${branchId}`;
      notifActionType = "chat";
      notifTitle = `Нове повідомлення: ${senderName}`;
    }

    const summaryText =
      String(msg.text || "").trim() ||
      (msg.imageUrl ? "📷 Фотографія" : "");
    if (!targetUserId || !summaryText) return;

    const notifDocId = `notif_${messageId}`;
    await db
      .collection("notifications")
      .doc(notifDocId)
      .set(
        {
          id: notifDocId,
          userId: targetUserId,
          title: notifTitle,
          message: summaryText,
          type: "chat_push",
          actionType: notifActionType,
          dialogId: chatId,
          senderId: String(msg.senderId || ""),
          senderName: senderName,
          icon: "messageSquare",
          isRead: false,
          timestamp: FieldValue.serverTimestamp(),
          ...(branchId ? { branchId } : {}),
        },
        { merge: true }
      );
  }
);

/**
 * 6. Aggregates deterministic coach ratings (`coach_ratings/{classId}_{clientId}`)
 * onto `users/{coachId}` and `coaches/{coachId}` using Admin SDK privileges.
 */
exports.onCoachRatingWritten = onDocumentWritten(
  {
    document: "coach_ratings/{ratingId}",
    region: REGION,
  },
  async (event) => {
    const beforeData = event.data?.before?.data() || null;
    const afterData = event.data?.after?.data() || null;
    const coachId = String(afterData?.coachId || beforeData?.coachId || "").trim();
    if (!coachId) return;

    const ratingsSnap = await db
      .collection("coach_ratings")
      .where("coachId", "==", coachId)
      .get();

    // Deduplicate by deterministic (classId, clientId) pair in case legacy random-ID docs exist
    const deduped = new Map();
    for (const doc of ratingsSnap.docs) {
      const d = doc.data() || {};
      const stars = Number(d.stars);
      if (!Number.isFinite(stars) || stars < 1 || stars > 5) continue;
      const key = `${String(d.classId || doc.id)}_${String(d.clientId || "")}`;
      deduped.set(key, stars);
    }

    const count = deduped.size;
    let avg = 5.0;
    if (count > 0) {
      let sum = 0;
      for (const s of deduped.values()) sum += s;
      avg = Number((sum / count).toFixed(2));
    }

    const payload = {
      rating: avg,
      ratingCount: count,
      ratingUpdatedAt: FieldValue.serverTimestamp(),
    };

    const userRef = db.collection("users").doc(coachId);
    const userSnap = await userRef.get();
    if (userSnap.exists) {
      await userRef.set(payload, { merge: true });
    }

    const coachRef = db.collection("coaches").doc(coachId);
    const coachSnap = await coachRef.get();
    if (coachSnap.exists) {
      await coachRef.set(payload, { merge: true });
    }
  }
);

function parseFirestoreTimestampMs(raw) {
  if (!raw) return NaN;
  if (typeof raw.toDate === "function") return raw.toDate().getTime();
  if (typeof raw === "number") return raw;
  if (typeof raw === "string") return Date.parse(raw);
  return NaN;
}

/**
 * Pure predicate deciding whether a class update freed up at least one spot
 * on an upcoming non-cancelled class and should alert waiting clients.
 */
function shouldNotifyWaitlistOnClassUpdate(
  beforeData,
  afterData,
  nowMs = Date.now()
) {
  if (!beforeData || !afterData) return false;
  if (afterData.isCancelled === true || afterData.status === "cancelled") {
    return false;
  }

  const beforeEnrolled = Array.isArray(beforeData.enrolledChildIds)
    ? beforeData.enrolledChildIds
    : [];
  const afterEnrolled = Array.isArray(afterData.enrolledChildIds)
    ? afterData.enrolledChildIds
    : [];
  const maxCapacity = Number(afterData.maxCapacity) || 0;

  if (
    !(
      beforeEnrolled.length > afterEnrolled.length &&
      afterEnrolled.length < maxCapacity
    )
  ) {
    return false;
  }

  const startMs = parseFirestoreTimestampMs(afterData.startTime);
  if (Number.isFinite(startMs) && startMs <= nowMs) {
    return false;
  }

  return true;
}

/**
 * 7. Triggers when a class is updated: removes waitlist entries for newly
 * enrolled participants and sends push alerts when a spot opens up.
 */
exports.onClassSpotOpenedNotifyWaitlist = onDocumentUpdated(
  {
    document: "classes/{classId}",
    region: REGION,
  },
  async (event) => {
    const beforeData = event.data?.before?.data() || null;
    const afterData = event.data?.after?.data() || null;
    if (!afterData) return;

    const classId = event.params.classId;
    const afterEnrolled = new Set(
      Array.isArray(afterData.enrolledChildIds)
        ? afterData.enrolledChildIds.map((x) => String(x))
        : []
    );

    const waitlistSnap = await db
      .collection("class_waitlist")
      .where("classId", "==", classId)
      .where("status", "==", "waiting")
      .get();

    if (waitlistSnap.empty) return;

    const cleanupBatch = db.batch();
    let cleanupCount = 0;
    const remainingDocs = [];
    for (const doc of waitlistSnap.docs) {
      const entry = doc.data() || {};
      const participantId = String(entry.participantId || "");
      if (participantId && afterEnrolled.has(participantId)) {
        cleanupBatch.delete(doc.ref);
        cleanupCount++;
      } else {
        remainingDocs.push(doc);
      }
    }
    if (cleanupCount > 0) {
      await cleanupBatch.commit();
    }

    const nowMs = Date.now();
    if (!shouldNotifyWaitlistOnClassUpdate(beforeData, afterData, nowMs)) {
      return;
    }

    const classTitle = String(afterData.title || afterData.category || "CitySwim");
    const branchId = String(afterData.branchId || "kyiv");
    const freeSpots = Math.max(
      1,
      (Number(afterData.maxCapacity) || 8) - afterEnrolled.size
    );

    const notifiedUsers = new Set();
    const alertBatch = db.batch();
    let alertCount = 0;

    for (const doc of remainingDocs) {
      const entry = doc.data() || {};
      const userId = String(entry.userId || "").trim();
      if (!userId || notifiedUsers.has(userId)) continue;

      const lastNotifiedMs = parseFirestoreTimestampMs(entry.lastNotifiedAt);
      if (
        Number.isFinite(lastNotifiedMs) &&
        nowMs - lastNotifiedMs < 5 * 60 * 1000
      ) {
        continue;
      }

      notifiedUsers.add(userId);
      const notifRef = db.collection("notifications").doc();
      alertBatch.set(notifRef, {
        userId,
        title: "Звільнилося місце в групі!",
        message: `${classTitle}: вільно ${freeSpots} — встигніть записатися у розкладі.`,
        type: "waitlist_spot",
        actionType: "calendar",
        icon: "calendarClock",
        iconColor: 0xFF38BDF8,
        branchId,
        classId,
        isRead: false,
        timestamp: FieldValue.serverTimestamp(),
      });
      alertBatch.update(doc.ref, {
        lastNotifiedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
      alertCount++;
    }

    if (alertCount > 0) {
      await alertBatch.commit();
    }
  }
);

function buildAppleWalletPassJson(sub, branchId, opts = {}) {
  const safeSub = sub || {};
  const subId = String(safeSub.id || "");
  const userId = String(safeSub.userId || "");
  const qrMessage = `SWIM_SUB:${subId}:${userId}`;
  const remaining = Number(safeSub.remainingClasses) || 0;
  const total = Number(safeSub.totalClasses) || remaining;
  const expiryIso =
    typeof safeSub.expiryDate === "string"
      ? safeSub.expiryDate.slice(0, 10)
      : "∞";

  return {
    formatVersion: 1,
    passTypeIdentifier:
      opts.passTypeId ||
      process.env.APPLE_PASS_TYPE_ID ||
      "pass.city.swim.school",
    serialNumber: subId,
    teamIdentifier: opts.teamId || process.env.APPLE_TEAM_ID || "CITYSWIM00",
    organizationName: "CitySwim",
    description: String(safeSub.serviceName || "CitySwim Pass"),
    logoText: branchId === "vienna" ? "CitySwim Vienna" : "CitySwim Kyiv",
    foregroundColor: "rgb(255, 255, 255)",
    backgroundColor: "rgb(4, 16, 29)",
    labelColor: "rgb(56, 189, 248)",
    barcode: {
      message: qrMessage,
      format: "PKBarcodeFormatQR",
      messageEncoding: "iso-8859-1",
    },
    barcodes: [
      {
        message: qrMessage,
        format: "PKBarcodeFormatQR",
        messageEncoding: "iso-8859-1",
      },
    ],
    generic: {
      primaryFields: [
        {
          key: "service",
          label: "CITYSWIM PASS",
          value: String(safeSub.serviceName || "Subscription"),
        },
      ],
      secondaryFields: [
        {
          key: "holder",
          label: "HOLDER",
          value: String(safeSub.ownerName || "Member"),
        },
        {
          key: "remaining",
          label: "CLASSES",
          value: `${remaining} / ${total}`,
        },
      ],
      auxiliaryFields: [
        {
          key: "validUntil",
          label: "VALID UNTIL",
          value: expiryIso,
        },
      ],
    },
  };
}

function buildGoogleWalletJwtPayload(sub, branchId, issuerId, opts = {}) {
  const safeSub = sub || {};
  const subId = String(safeSub.id || "");
  const userId = String(safeSub.userId || "");
  const classId = `${issuerId}.cityswim_pass`;
  const objectId = `${issuerId}.cityswim_${subId.replace(/[^a-zA-Z0-9_.-]/g, "_")}`;
  const remaining = Number(safeSub.remainingClasses) || 0;
  const total = Number(safeSub.totalClasses) || remaining;

  return {
    iss: opts.clientEmail || process.env.GOOGLE_WALLET_CLIENT_EMAIL || "",
    aud: "google",
    typ: "savetowallet",
    iat: Math.floor((opts.nowMs || Date.now()) / 1000),
    origins: opts.origins || ["https://city-swim.web.app"],
    payload: {
      genericClasses: [
        {
          id: classId,
        },
      ],
      genericObjects: [
        {
          id: objectId,
          classId,
          state: "ACTIVE",
          hexBackgroundColor: "#04101D",
          cardTitle: {
            defaultValue: {
              language: "uk",
              value:
                branchId === "vienna" ? "CitySwim Vienna" : "CitySwim Kyiv",
            },
          },
          header: {
            defaultValue: {
              language: "uk",
              value: String(safeSub.serviceName || "CitySwim Pass"),
            },
          },
          subheader: {
            defaultValue: {
              language: "uk",
              value: String(safeSub.ownerName || "Member"),
            },
          },
          barcode: {
            type: "QR_CODE",
            value: `SWIM_SUB:${subId}:${userId}`,
          },
          textModulesData: [
            {
              id: "remaining",
              header: "Залишок занять",
              body: `${remaining} / ${total}`,
            },
          ],
        },
      ],
    },
  };
}

function signRs256Jwt(payloadObj, privateKeyPem) {
  const b64Url = (input) =>
    Buffer.from(input)
      .toString("base64")
      .replace(/=/g, "")
      .replace(/\+/g, "-")
      .replace(/\//g, "_");
  const headerB64 = b64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payloadB64 = b64Url(JSON.stringify(payloadObj));
  const unsigned = `${headerB64}.${payloadB64}`;
  const signer = crypto.createSign("RSA-SHA256");
  signer.update(unsigned);
  const sig = signer
    .sign(privateKeyPem.replace(/\\n/g, "\n"), "base64")
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");
  return `${unsigned}.${sig}`;
}

/**
 * 8. Generates an Apple Wallet or Google Wallet pass payload/saveUrl for an
 * active, non-frozen subscription belonging to the authenticated caller/family.
 */
exports.generateWalletPass = onRequest(
  { region: REGION, cors: CORS_ALLOWLIST },
  async (req, res) => {
    if (req.method === "OPTIONS") {
      return res.status(204).send("");
    }
    if (req.method !== "POST") {
      return res.status(405).json({ error: "Method not allowed" });
    }

    try {
      const authHeader = String(req.headers.authorization || "");
      const idToken = authHeader.startsWith("Bearer ")
        ? authHeader.slice(7).trim()
        : "";
      if (!idToken) {
        return res.status(401).json({ error: "Missing authorization token" });
      }
      const decoded = await adminAuth.verifyIdToken(idToken, true);
      const callerUid = decoded.uid;

      const subscriptionId = String(req.body?.subscriptionId || "").trim();
      const platform =
        req.body?.platform === "apple" ? "apple" : "google";
      if (!subscriptionId) {
        return res.status(400).json({ error: "subscriptionId is required" });
      }

      const subDoc = await db
        .collection("subscriptions")
        .doc(subscriptionId)
        .get();
      if (!subDoc.exists) {
        return res.status(404).json({ error: "Subscription not found" });
      }
      const subData = { id: subDoc.id, ...subDoc.data() };
      const ownerUid = String(subData.userId || "");

      let authorized = ownerUid === callerUid;
      if (!authorized) {
        const callerDoc = await db.collection("users").doc(callerUid).get();
        const role = String(callerDoc.data()?.role || "");
        if (["admin", "coach", "owner", "superAdmin"].includes(role)) {
          authorized = true;
        }
      }
      if (!authorized && ownerUid) {
        const famSnap = await db
          .collection("families")
          .where("parentIds", "array-contains", callerUid)
          .limit(5)
          .get();
        authorized = famSnap.docs.some((f) => {
          const parentIds = Array.isArray(f.data()?.parentIds)
            ? f.data().parentIds
            : [];
          return parentIds.includes(ownerUid);
        });
      }
      if (!authorized) {
        return res.status(403).json({ error: "Forbidden" });
      }

      const frozenMs = parseFirestoreTimestampMs(subData.frozenUntil);
      const isFrozen = Number.isFinite(frozenMs) && frozenMs > Date.now();
      const remaining = Number(subData.remainingClasses) || 0;
      if (
        subData.isActive !== true ||
        subData.pendingApproval === true ||
        isFrozen ||
        remaining <= 0
      ) {
        return res
          .status(400)
          .json({ error: "Subscription is not eligible for Wallet pass" });
      }

      const branchId = String(subData.branchId || "kyiv");
      if (platform === "google") {
        const issuerId = process.env.GOOGLE_WALLET_ISSUER_ID || "";
        const clientEmail = process.env.GOOGLE_WALLET_CLIENT_EMAIL || "";
        const privateKey = process.env.GOOGLE_WALLET_PRIVATE_KEY || "";
        const claims = buildGoogleWalletJwtPayload(
          subData,
          branchId,
          issuerId || "UNCONFIGURED_ISSUER",
          { clientEmail }
        );
        if (issuerId && clientEmail && privateKey) {
          const jwt = signRs256Jwt(claims, privateKey);
          return res.status(200).json({
            status: "ready",
            provider: "google",
            saveUrl: `https://pay.google.com/gp/v/save/${jwt}`,
          });
        }
        return res.status(200).json({
          status: "unconfigured",
          provider: "google",
          passPreview: claims,
        });
      }

      const applePassTypeId = process.env.APPLE_PASS_TYPE_ID || "";
      const appleTeamId = process.env.APPLE_TEAM_ID || "";
      const passJson = buildAppleWalletPassJson(subData, branchId, {
        passTypeId: applePassTypeId || undefined,
        teamId: appleTeamId || undefined,
      });
      return res.status(200).json({
        status: "unconfigured",
        provider: "apple",
        passPreview: passJson,
      });
    } catch (error) {
      console.error("generateWalletPass error:", error);
      return res.status(500).json({ error: "Internal server error" });
    }
  }
);

Object.defineProperty(exports, "__testHelpers", {
  value: {
    KYIV_PACKAGE_CATALOG,
    isSandboxAllowed,
    computeVerifiedKyivOrderPricing,
    validateLiqPaySettlementPayload,
    getLiqPayReturnPageI18n,
    collectUserFcmTokens,
    shouldNotifyWaitlistOnClassUpdate,
    buildAppleWalletPassJson,
    buildGoogleWalletJwtPayload,
    ...authTestHelpers,
  },
  enumerable: false,
});
