const { onRequest } = require("firebase-functions/v2/https");
const { getAuth } = require("firebase-admin/auth");
const {
  getFirestore,
  FieldValue,
} = require("firebase-admin/firestore");
const crypto = require("crypto");

const REGION = "europe-west1";
const LEGACY_PASSWORD_SALT = "city_swim_salt_2026_x9";
const PASSWORD_HASH_PREFIX = "sha256$";
const BASE32_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
const RATE_LIMIT_WINDOW_MS = 10 * 60 * 1000;
const RATE_LIMIT_MAX_FAILURES = 10;

function generateSaltHex(byteLength = 16) {
  return crypto.randomBytes(byteLength).toString("hex");
}

function computeSaltedDigest(salt, cleanPassword) {
  return crypto
    .createHash("sha256")
    .update(`${salt}:${cleanPassword}`, "utf8")
    .digest("hex");
}

function hashPassword(password, explicitSalt) {
  const clean = String(password || "").trim();
  if (!clean) {
    throw new Error("Password cannot be empty");
  }
  const salt =
    typeof explicitSalt === "string" && explicitSalt.trim().length > 0
      ? explicitSalt.trim()
      : generateSaltHex(16);
  const digest = computeSaltedDigest(salt, clean);
  return `${PASSWORD_HASH_PREFIX}${salt}$${digest}`;
}

function isLegacyHexHash(value) {
  return typeof value === "string" && /^[0-9a-fA-F]{64}$/.test(value);
}

function isModernSaltedHash(value) {
  if (typeof value !== "string" || !value.startsWith(PASSWORD_HASH_PREFIX)) {
    return false;
  }
  const parts = value.split("$");
  return parts.length === 3 && parts[1].length > 0 && isLegacyHexHash(parts[2]);
}

function constantTimeStringEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string") return false;
  const bufA = Buffer.from(a, "utf8");
  const bufB = Buffer.from(b, "utf8");
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

function verifyPassword(inputPassword, storedCredential) {
  const cleanInput = String(inputPassword || "").trim();
  const cleanStored = String(storedCredential || "").trim();
  if (!cleanInput || !cleanStored) return false;

  if (isModernSaltedHash(cleanStored)) {
    if (cleanInput === cleanStored) return false;
    const parts = cleanStored.split("$");
    const salt = parts[1];
    const expectedDigest = parts[2].toLowerCase();
    const actualDigest = computeSaltedDigest(salt, cleanInput).toLowerCase();
    return constantTimeStringEqual(actualDigest, expectedDigest);
  }

  if (isLegacyHexHash(cleanStored)) {
    if (cleanInput.toLowerCase() === cleanStored.toLowerCase()) return false;
    const actualLegacy = computeSaltedDigest(
      LEGACY_PASSWORD_SALT,
      cleanInput
    ).toLowerCase();
    return constantTimeStringEqual(actualLegacy, cleanStored.toLowerCase());
  }

  return constantTimeStringEqual(cleanInput, cleanStored);
}

function needsPasswordRehash(storedCredential) {
  if (!storedCredential || typeof storedCredential !== "string") return true;
  return !isModernSaltedHash(storedCredential.trim());
}

function generateBase32Secret(length = 32) {
  const bytes = crypto.randomBytes(length);
  let out = "";
  for (let i = 0; i < length; i++) {
    out += BASE32_ALPHABET[bytes[i] % BASE32_ALPHABET.length];
  }
  return out;
}

function base32Decode(input) {
  const clean = String(input || "")
    .replace(/[^A-Za-z2-7]/g, "")
    .toUpperCase();
  if (!clean) return Buffer.alloc(0);

  let buffer = 0;
  let bitsLeft = 0;
  const result = [];
  for (let i = 0; i < clean.length; i++) {
    const val = BASE32_ALPHABET.indexOf(clean[i]);
    if (val < 0) continue;
    buffer = (buffer << 5) | val;
    bitsLeft += 5;
    if (bitsLeft >= 8) {
      bitsLeft -= 8;
      result.push((buffer >> bitsLeft) & 0xff);
    }
  }
  return Buffer.from(result);
}

function generateHotpCode(base32Secret, counter, digits = 6) {
  const keyBytes = base32Decode(base32Secret);
  if (keyBytes.length === 0) return "";
  const counterBytes = Buffer.alloc(8);
  let temp = Math.floor(Number(counter));
  for (let i = 7; i >= 0; i--) {
    counterBytes[i] = temp & 0xff;
    temp = Math.floor(temp / 256);
  }
  const hmac = crypto.createHmac("sha1", keyBytes).update(counterBytes).digest();
  const offset = hmac[hmac.length - 1] & 0x0f;
  const binary =
    ((hmac[offset] & 0x7f) << 24) |
    ((hmac[offset + 1] & 0xff) << 16) |
    ((hmac[offset + 2] & 0xff) << 8) |
    (hmac[offset + 3] & 0xff);
  const mod = Math.pow(10, digits);
  return String(binary % mod).padStart(digits, "0");
}

function verifyTotpCode(
  inputCode,
  base32Secret,
  { nowMs = Date.now(), window = 1, periodSeconds = 30, digits = 6 } = {}
) {
  const cleanCode = String(inputCode || "").replace(/\D/g, "");
  if (cleanCode.length !== digits) return false;
  const cleanSecret = String(base32Secret || "")
    .replace(/[^A-Za-z2-7]/g, "")
    .toUpperCase();
  if (!cleanSecret) return false;

  const currentCounter = Math.floor(nowMs / 1000 / periodSeconds);
  for (let offset = -window; offset <= window; offset++) {
    const candidate = generateHotpCode(
      cleanSecret,
      currentCounter + offset,
      digits
    );
    if (candidate && constantTimeStringEqual(cleanCode, candidate)) {
      return true;
    }
  }
  return false;
}

function buildOtpAuthUri({
  accountName,
  secret,
  issuer = "CitySwim",
  digits = 6,
  period = 30,
}) {
  const cleanSecret = String(secret || "")
    .replace(/\s+/g, "")
    .toUpperCase();
  const cleanIssuer = String(issuer || "CitySwim").trim();
  const cleanAccount = String(accountName || "staff").trim();
  const label = `${encodeURIComponent(cleanIssuer)}:${encodeURIComponent(
    cleanAccount
  )}`;
  const params = new URLSearchParams({
    secret: cleanSecret,
    issuer: cleanIssuer,
    algorithm: "SHA1",
    digits: String(digits),
    period: String(period),
  });
  return `otpauth://totp/${label}?${params.toString()}`;
}

function sanitizeUserPayload(docId, rawData) {
  const copy = { ...(rawData || {}) };
  delete copy.password;
  delete copy.totpSecret;
  copy.id =
    typeof copy.id === "string" && copy.id.trim().length > 0
      ? copy.id.trim()
      : docId;
  return copy;
}

function normalizePhoneDigits(raw) {
  return String(raw || "").replace(/\D/g, "");
}

function canAutoMergeByUnverifiedPhone(candidateData, currentUserEmail) {
  if (!candidateData || typeof candidateData !== "object") return false;
  if (candidateData.mergedInto != null) return false;
  const role = String(candidateData.role || "parent")
    .trim()
    .toLowerCase();
  if (role !== "parent") return false;
  const existingEmail = String(candidateData.email || "")
    .trim()
    .toLowerCase();
  const normalizedCurrentEmail = String(currentUserEmail || "")
    .trim()
    .toLowerCase();
  if (existingEmail.length > 0 && existingEmail !== normalizedCurrentEmail) {
    return false;
  }
  return true;
}

function isTrustedVerifiedTokenForEmailMerge(decodedToken) {
  if (!decodedToken || typeof decodedToken !== "object") return false;
  if (decodedToken.email_verified === true) return true;
  const provider = decodedToken.firebase?.sign_in_provider;
  return provider === "google.com" || provider === "apple.com";
}

function extractClientIp(req) {
  const xff = String(req.headers?.["x-forwarded-for"] || "");
  if (xff) {
    return xff.split(",")[0].trim();
  }
  return String(req.ip || "unknown");
}

async function checkRateLimit(db, ip, loginKey) {
  const bucketHash = crypto
    .createHash("sha256")
    .update(`${ip}:${String(loginKey || "").toLowerCase()}`, "utf8")
    .digest("hex")
    .slice(0, 40);
  const ref = db.collection("auth_rate_limits").doc(bucketHash);
  const snap = await ref.get();
  const now = Date.now();
  if (snap.exists) {
    const data = snap.data() || {};
    const windowStart = Number(data.windowStartMs || 0);
    const failures = Number(data.failures || 0);
    if (now - windowStart < RATE_LIMIT_WINDOW_MS && failures >= RATE_LIMIT_MAX_FAILURES) {
      const err = new Error(
        "Забагато невдалих спроб входу. Зачекайте кілька хвилин і спробуйте знову."
      );
      err.statusCode = 429;
      throw err;
    }
  }
  return ref;
}

async function recordAuthFailure(rateRef) {
  if (!rateRef) return;
  const db = rateRef.firestore;
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(rateRef);
    if (!snap.exists) {
      tx.set(rateRef, {
        failures: 1,
        windowStartMs: now,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return;
    }
    const data = snap.data() || {};
    const windowStart = Number(data.windowStartMs || 0);
    if (now - windowStart >= RATE_LIMIT_WINDOW_MS) {
      tx.set(rateRef, {
        failures: 1,
        windowStartMs: now,
        updatedAt: FieldValue.serverTimestamp(),
      });
    } else {
      tx.update(rateRef, {
        failures: Number(data.failures || 0) + 1,
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
  });
}

async function clearAuthFailures(rateRef) {
  if (!rateRef) return;
  await rateRef.delete().catch(() => {});
}

async function loadAndMigrateSecret(db, userId, userDocData, coachDocData) {
  const secretRef = db.collection("user_secrets").doc(userId);
  const secretSnap = await secretRef.get();
  const secretData = secretSnap.exists ? secretSnap.data() || {} : {};

  const legacyPassword =
    (typeof userDocData?.password === "string" && userDocData.password.trim()) ||
    (typeof coachDocData?.password === "string" && coachDocData.password.trim()) ||
    "";
  const legacyTotpSecret =
    (typeof userDocData?.totpSecret === "string" &&
      userDocData.totpSecret.trim()) ||
    (typeof coachDocData?.totpSecret === "string" &&
      coachDocData.totpSecret.trim()) ||
    "";
  const legacyTotpEnabled =
    userDocData?.totpEnabled === true || coachDocData?.totpEnabled === true;

  let passwordHash =
    typeof secretData.passwordHash === "string"
      ? secretData.passwordHash.trim()
      : "";
  let totpSecret =
    typeof secretData.totpSecret === "string"
      ? secretData.totpSecret.trim()
      : "";
  let totpEnabled =
    typeof secretData.totpEnabled === "boolean"
      ? secretData.totpEnabled
      : legacyTotpEnabled;

  let needsMigrationWrite = false;
  if (!passwordHash && legacyPassword) {
    passwordHash = isModernSaltedHash(legacyPassword)
      ? legacyPassword
      : isLegacyHexHash(legacyPassword)
        ? legacyPassword
        : hashPassword(legacyPassword);
    needsMigrationWrite = true;
  }
  if (!totpSecret && legacyTotpSecret) {
    totpSecret = legacyTotpSecret;
    needsMigrationWrite = true;
  }

  const hasOpenSecretsOnUsers =
    Boolean(userDocData && ("password" in userDocData || "totpSecret" in userDocData));
  const hasOpenSecretsOnCoaches =
    Boolean(coachDocData && ("password" in coachDocData || "totpSecret" in coachDocData));

  if (needsMigrationWrite || hasOpenSecretsOnUsers || hasOpenSecretsOnCoaches) {
    const batch = db.batch();
    batch.set(
      secretRef,
      {
        userId,
        ...(passwordHash ? { passwordHash } : {}),
        ...(totpSecret ? { totpSecret } : {}),
        totpEnabled,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
    if (hasOpenSecretsOnUsers) {
      batch.set(
        db.collection("users").doc(userId),
        {
          password: FieldValue.delete(),
          totpSecret: FieldValue.delete(),
          totpEnabled,
        },
        { merge: true }
      );
    }
    if (hasOpenSecretsOnCoaches) {
      batch.set(
        db.collection("coaches").doc(userId),
        {
          password: FieldValue.delete(),
          totpSecret: FieldValue.delete(),
          totpEnabled,
        },
        { merge: true }
      );
    }
    await batch.commit();
  }

  return { passwordHash, totpSecret, totpEnabled, secretRef };
}

function buildRoleClaims(docId, userData, roleFallback = "parent") {
  const rawRole = String(userData?.role || roleFallback).trim();
  const normalizedLower = rawRole.toLowerCase();
  let role = "parent";
  if (normalizedLower === "superadmin") role = "superAdmin";
  else if (normalizedLower === "owner") role = "owner";
  else if (normalizedLower === "admin") role = "admin";
  else if (normalizedLower === "coach") role = "coach";

  const branchId =
    typeof userData?.branchId === "string" && userData.branchId.trim()
      ? userData.branchId.trim()
      : null;
  const branchIds = Array.isArray(userData?.branchIds)
    ? userData.branchIds
        .map((b) => String(b || "").trim())
        .filter((b) => b.length > 0)
    : branchId
      ? [branchId]
      : [];

  return {
    role,
    appUserId: docId,
    ...(branchId ? { branchId } : {}),
    branchIds,
  };
}

async function issueTokenAndSetClaims(adminAuth, docId, userData, roleFallback) {
  const claims = buildRoleClaims(docId, userData, roleFallback);
  const displayName =
    typeof userData?.name === "string" && userData.name.trim()
      ? userData.name.trim()
      : docId;

  try {
    await adminAuth.getUser(docId);
  } catch (err) {
    if (err?.code === "auth/user-not-found") {
      await adminAuth.createUser({
        uid: docId,
        displayName,
      });
    } else {
      throw err;
    }
  }

  await adminAuth.setCustomUserClaims(docId, claims);
  const customToken = await adminAuth.createCustomToken(docId, claims);
  return { customToken, claims };
}

async function resolveStaffRecord(db, rawLogin) {
  const login = String(rawLogin || "")
    .trim()
    .toLowerCase();
  if (!login) return null;

  const usersCol = db.collection("users");
  const coachesCol = db.collection("coaches");

  // 1. Exact loginId query (case-insensitive check across direct + lowercased)
  const loginVariants = Array.from(
    new Set([String(rawLogin || "").trim(), login])
  ).filter(Boolean);
  for (const candidate of loginVariants) {
    const snap = await usersCol.where("loginId", "==", candidate).limit(5).get();
    for (const doc of snap.docs) {
      const r = String(doc.data()?.role || "").toLowerCase();
      if (["owner", "superadmin", "admin", "coach"].includes(r)) {
        const coachSnap = r === "coach" ? await coachesCol.doc(doc.id).get() : null;
        return {
          docId: doc.id,
          userData: doc.data() || {},
          coachData: coachSnap?.exists ? coachSnap.data() || {} : null,
        };
      }
    }
  }

  // 2. Canonical aliases for owner / branch admins
  let canonicalDocId = null;
  if (
    login === "owner" ||
    login === "owner@cityswim.com" ||
    login === "owner@gmail.com"
  ) {
    canonicalDocId = "mock_owner";
  } else if (
    login === "admin" ||
    login === "admin_kyiv" ||
    login === "admin@cityswim.com" ||
    login === "admin@gmail.com" ||
    login === "admin.kyiv@cityswim.com"
  ) {
    canonicalDocId = "admin";
  } else if (
    login === "admin_vienna" ||
    login === "vienna.admin@cityswim.at" ||
    login === "admin.vienna@cityswim.com"
  ) {
    canonicalDocId = "admin_vienna";
  } else if (login.startsWith("admin_")) {
    canonicalDocId = login;
  } else {
    const branchAdminMatch = login.match(/^admin\.([a-z0-9_-]+)@cityswim\./);
    if (branchAdminMatch) {
      canonicalDocId =
        branchAdminMatch[1] === "kyiv" ? "admin" : `admin_${branchAdminMatch[1]}`;
    }
  }

  if (canonicalDocId) {
    const docSnap = await usersCol.doc(canonicalDocId).get();
    if (docSnap.exists) {
      return {
        docId: docSnap.id,
        userData: docSnap.data() || {},
        coachData: null,
      };
    }
  }

  // 3. Direct docId or coaches collection lookup
  const directUser = await usersCol.doc(login).get();
  if (directUser.exists) {
    const r = String(directUser.data()?.role || "").toLowerCase();
    if (["owner", "superadmin", "admin", "coach"].includes(r)) {
      const coachSnap = r === "coach" ? await coachesCol.doc(login).get() : null;
      return {
        docId: directUser.id,
        userData: directUser.data() || {},
        coachData: coachSnap?.exists ? coachSnap.data() || {} : null,
      };
    }
  }

  for (const candidate of loginVariants) {
    const coachQuery = await coachesCol
      .where("loginId", "==", candidate)
      .limit(1)
      .get();
    if (!coachQuery.empty) {
      const cDoc = coachQuery.docs[0];
      const uDoc = await usersCol.doc(cDoc.id).get();
      return {
        docId: cDoc.id,
        userData: uDoc.exists ? uDoc.data() || {} : { ...cDoc.data(), role: "coach" },
        coachData: cDoc.data() || {},
      };
    }
  }

  // 4. Case-insensitive scan over staff docs only (bounded small set)
  const staffSnap = await usersCol
    .where("role", "in", ["owner", "superAdmin", "admin", "coach"])
    .get();
  for (const doc of staffSnap.docs) {
    const d = doc.data() || {};
    const dLogin = String(d.loginId || "")
      .trim()
      .toLowerCase();
    if (dLogin === login || doc.id.toLowerCase() === login) {
      const r = String(d.role || "").toLowerCase();
      const coachSnap = r === "coach" ? await coachesCol.doc(doc.id).get() : null;
      return {
        docId: doc.id,
        userData: d,
        coachData: coachSnap?.exists ? coachSnap.data() || {} : null,
      };
    }
  }

  return null;
}

async function verifyBearerCaller(req, db, adminAuth) {
  const authHeader = String(req.headers?.authorization || "");
  if (!authHeader.startsWith("Bearer ")) {
    const err = new Error("Необхідна авторизація (відсутній токен сесії)");
    err.statusCode = 401;
    throw err;
  }
  const idToken = authHeader.slice(7).trim();
  if (!idToken) {
    const err = new Error("Порожній токен авторизації");
    err.statusCode = 401;
    throw err;
  }
  let decoded;
  try {
    decoded = await adminAuth.verifyIdToken(idToken);
  } catch (_) {
    const err = new Error("Сесія недійсна або застаріла. Увійдіть повторно.");
    err.statusCode = 401;
    throw err;
  }

  const callerUid = decoded.uid;
  const userSnap = await db.collection("users").doc(callerUid).get();
  const userData = userSnap.exists ? userSnap.data() || {} : {};
  const tokenRole = String(decoded.role || "");
  const docRole = String(userData.role || "");
  const effectiveRole =
    tokenRole && ["superAdmin", "owner", "admin", "coach", "parent"].includes(tokenRole)
      ? tokenRole
      : ["superAdmin", "owner", "admin", "coach"].includes(docRole)
        ? docRole
        : "parent";

  const branchId =
    decoded.branchId ||
    (typeof userData.branchId === "string" ? userData.branchId : null);
  const branchIds = Array.isArray(decoded.branchIds)
    ? decoded.branchIds
    : Array.isArray(userData.branchIds)
      ? userData.branchIds
      : branchId
        ? [branchId]
        : [];

  return {
    uid: callerUid,
    decoded,
    role: effectiveRole,
    branchId,
    branchIds,
    userData,
  };
}

function callerManagesBranch(caller, targetBranchId) {
  if (caller.role === "superAdmin" || caller.role === "owner") return true;
  if (caller.role !== "admin") return false;
  if (!targetBranchId) return false;
  return (
    caller.branchId === targetBranchId ||
    (Array.isArray(caller.branchIds) && caller.branchIds.includes(targetBranchId))
  );
}

/**
 * Extracts the highest numeric suffix from `clientN` login identifiers.
 */
function extractMaxClientLoginNumber(loginIds) {
  let maxNum = 0;
  if (!loginIds) return 0;
  for (const raw of loginIds) {
    const clean = String(raw || "").trim().toLowerCase();
    const match = /^client(\d+)$/.exec(clean);
    if (match) {
      const parsed = parseInt(match[1], 10);
      if (Number.isFinite(parsed) && parsed > maxNum) {
        maxNum = parsed;
      }
    }
  }
  return maxNum;
}

/**
 * Atomically allocates the next unique `clientN` loginId via `/system_counters/client_login_seq`
 * without scanning `/users` on every onboarding/client creation and without race conditions.
 */
async function allocateNextClientLoginId(db) {
  const counterRef = db.collection("system_counters").doc("client_login_seq");
  let bootstrapMax = 0;
  const initialCounterSnap = await counterRef.get();
  if (!initialCounterSnap.exists) {
    const existingUsersSnap = await db.collection("users").select("loginId").get();
    bootstrapMax = extractMaxClientLoginNumber(
      existingUsersSnap.docs.map((d) => d.data()?.loginId)
    );
  }

  return db.runTransaction(async (tx) => {
    const counterSnap = await tx.get(counterRef);
    const currentLast = counterSnap.exists
      ? Math.max(Number(counterSnap.data()?.lastAllocated || 0), bootstrapMax)
      : bootstrapMax;

    for (let offset = 1; offset <= 25; offset++) {
      const candidateNum = currentLast + offset;
      const candidateLogin = `client${candidateNum}`;
      const conflictSnap = await tx.get(
        db.collection("users").where("loginId", "==", candidateLogin).limit(1)
      );
      if (conflictSnap.empty) {
        tx.set(
          counterRef,
          {
            lastAllocated: candidateNum,
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
        return candidateLogin;
      }
    }

    // Extreme fallback if 25 sequential manual logins collided ahead of the counter
    const fallbackNum = currentLast + 26 + (Date.now() % 1000);
    const fallbackLogin = `client${fallbackNum}`;
    tx.set(
      counterRef,
      {
        lastAllocated: fallbackNum,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
    return fallbackLogin;
  });
}

async function migrateLinkedClientDocuments(db, oldUserId, newUserId, oldUserData) {
  if (!oldUserId || !newUserId || oldUserId === newUserId) return;

  const subsByUser = await db
    .collection("subscriptions")
    .where("userId", "==", oldUserId)
    .get();
  const subsBySnake = await db
    .collection("subscriptions")
    .where("user_id", "==", oldUserId)
    .get();
  const childrenSnap = await db
    .collection("children")
    .where("parentId", "==", oldUserId)
    .get();
  const paymentsByCamel = await db
    .collection("payments")
    .where("clientId", "==", oldUserId)
    .get();
  const paymentsBySnake = await db
    .collection("payments")
    .where("client_id", "==", oldUserId)
    .get();
  const familiesSnap = await db
    .collection("families")
    .where("parentIds", "array-contains", oldUserId)
    .get();
  const notifsSnap = await db
    .collection("notifications")
    .where("userId", "==", oldUserId)
    .get();
  const classesSnap = await db
    .collection("classes")
    .where("enrolledChildIds", "array-contains", oldUserId)
    .get();

  const batch = db.batch();
  for (const doc of subsByUser.docs) {
    batch.update(doc.ref, { userId: newUserId });
  }
  for (const doc of subsBySnake.docs) {
    batch.update(doc.ref, { userId: newUserId, user_id: newUserId });
  }
  for (const doc of childrenSnap.docs) {
    const cData = doc.data() || {};
    const pIds = Array.isArray(cData.parentIds)
      ? cData.parentIds.map((id) => (id === oldUserId ? newUserId : id))
      : [newUserId];
    batch.update(doc.ref, {
      parentId: newUserId,
      parentIds: Array.from(new Set(pIds)),
    });
  }
  for (const doc of paymentsByCamel.docs) {
    batch.update(doc.ref, { clientId: newUserId });
  }
  for (const doc of paymentsBySnake.docs) {
    batch.update(doc.ref, { clientId: newUserId, client_id: newUserId });
  }
  for (const doc of familiesSnap.docs) {
    const fData = doc.data() || {};
    const nextParentIds = (fData.parentIds || []).map((id) =>
      id === oldUserId ? newUserId : id
    );
    const nextNames = { ...(fData.parentNames || {}) };
    if (nextNames[oldUserId]) {
      nextNames[newUserId] = nextNames[oldUserId];
      delete nextNames[oldUserId];
    }
    const nextPhones = { ...(fData.parentPhones || {}) };
    if (nextPhones[oldUserId]) {
      nextPhones[newUserId] = nextPhones[oldUserId];
      delete nextPhones[oldUserId];
    }
    batch.update(doc.ref, {
      primaryParentId:
        fData.primaryParentId === oldUserId ? newUserId : fData.primaryParentId,
      parentIds: Array.from(new Set(nextParentIds)),
      parentNames: nextNames,
      parentPhones: nextPhones,
    });
  }
  for (const doc of notifsSnap.docs) {
    batch.update(doc.ref, { userId: newUserId });
  }
  for (const doc of classesSnap.docs) {
    const clsData = doc.data() || {};
    const enrolled = Array.isArray(clsData.enrolledChildIds)
      ? clsData.enrolledChildIds.map((id) => (id === oldUserId ? newUserId : id))
      : [];
    const updates = {
      enrolledChildIds: Array.from(new Set(enrolled)),
    };
    if (
      clsData.bookedSubscriptions &&
      typeof clsData.bookedSubscriptions === "object" &&
      clsData.bookedSubscriptions[oldUserId]
    ) {
      const nextBooked = { ...clsData.bookedSubscriptions };
      nextBooked[newUserId] = nextBooked[oldUserId];
      delete nextBooked[oldUserId];
      updates.bookedSubscriptions = nextBooked;
    }
    batch.update(doc.ref, updates);
  }

  batch.set(
    db.collection("users").doc(oldUserId),
    {
      mergedInto: newUserId,
      mergedAt: FieldValue.serverTimestamp(),
      isActive: false,
      password: FieldValue.delete(),
      totpSecret: FieldValue.delete(),
    },
    { merge: true }
  );

  await batch.commit();
}

const authGateway = onRequest(
  { region: REGION, cors: true, invoker: "public" },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ ok: false, error: "Method Not Allowed" });
      return;
    }

    const db = getFirestore();
    const adminAuth = getAuth();
    const body = req.body && typeof req.body === "object" ? req.body : {};
    const action = String(body.action || "").trim();
    const ip = extractClientIp(req);

    try {
      if (action === "staffSignIn") {
        const login = String(body.login || "")
          .trim()
          .toLowerCase();
        const password = String(body.password || "").trim();
        if (!login || !password) {
          res
            .status(400)
            .json({ ok: false, error: "Введіть логін та пароль співробітника" });
          return;
        }

        const rateRef = await checkRateLimit(db, ip, `staff:${login}`);
        const resolved = await resolveStaffRecord(db, login);
        if (!resolved) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: `Співробітника з логіном "${body.login}" не знайдено або невірний пароль`,
          });
          return;
        }

        const { docId, userData, coachData } = resolved;
        const secretState = await loadAndMigrateSecret(
          db,
          docId,
          userData,
          coachData
        );

        if (
          !secretState.passwordHash ||
          !verifyPassword(password, secretState.passwordHash)
        ) {
          await recordAuthFailure(rateRef);
          res.status(401).json({ ok: false, error: "Невірний пароль" });
          return;
        }

        await clearAuthFailures(rateRef);
        if (needsPasswordRehash(secretState.passwordHash)) {
          await secretState.secretRef.set(
            {
              userId: docId,
              passwordHash: hashPassword(password),
              updatedAt: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
        }

        const { customToken, claims } = await issueTokenAndSetClaims(
          adminAuth,
          docId,
          userData,
          "coach"
        );
        res.status(200).json({
          ok: true,
          customToken,
          claims,
          user: sanitizeUserPayload(docId, {
            ...userData,
            role: claims.role,
          }),
        });
        return;
      }

      if (action === "staffTotpSignIn") {
        const login = String(body.login || "")
          .trim()
          .toLowerCase();
        const totpCode = String(body.totpCode || "").replace(/\D/g, "");
        if (!login || totpCode.length !== 6) {
          res.status(400).json({
            ok: false,
            error: "Введіть логін та 6-значний код із Google Authenticator",
          });
          return;
        }

        const rateRef = await checkRateLimit(db, ip, `totp:${login}`);
        const resolved = await resolveStaffRecord(db, login);
        if (!resolved) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний логін або код Google Authenticator",
          });
          return;
        }

        const { docId, userData, coachData } = resolved;
        const secretState = await loadAndMigrateSecret(
          db,
          docId,
          userData,
          coachData
        );
        if (
          !secretState.totpEnabled ||
          !secretState.totpSecret ||
          !verifyTotpCode(totpCode, secretState.totpSecret)
        ) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний або неактивований код Google Authenticator",
          });
          return;
        }

        await clearAuthFailures(rateRef);
        const { customToken, claims } = await issueTokenAndSetClaims(
          adminAuth,
          docId,
          userData,
          "coach"
        );
        res.status(200).json({
          ok: true,
          customToken,
          claims,
          user: sanitizeUserPayload(docId, {
            ...userData,
            role: claims.role,
            totpEnabled: true,
          }),
        });
        return;
      }

      if (action === "clientLoginSignIn") {
        const rawLogin = String(body.login || "").trim();
        const login = rawLogin.toLowerCase();
        const password = String(body.password || "").trim();
        if (!login || !password) {
          res.status(400).json({ ok: false, error: "Введіть логін та пароль" });
          return;
        }

        const rateRef = await checkRateLimit(db, ip, `client:${login}`);
        const usersCol = db.collection("users");
        let matchedDoc = null;

        // 1. Exact loginId or email match
        const byLogin = await usersCol.where("loginId", "==", login).limit(3).get();
        matchedDoc =
          byLogin.docs.find((d) => d.data()?.mergedInto == null) || null;

        if (!matchedDoc && login.includes("@")) {
          const byEmail = await usersCol.where("email", "==", login).limit(3).get();
          matchedDoc =
            byEmail.docs.find((d) => d.data()?.mergedInto == null) || null;
        }

        // 2. Exact phone or unique last-9 digits match
        const digits = normalizePhoneDigits(rawLogin);
        if (!matchedDoc && digits.length >= 9) {
          const normalizedPlus = rawLogin.startsWith("+") ? rawLogin : `+${digits}`;
          const byPhone = await usersCol
            .where("phone", "==", normalizedPlus)
            .limit(3)
            .get();
          matchedDoc =
            byPhone.docs.find((d) => d.data()?.mergedInto == null) || null;

          if (!matchedDoc) {
            const last9 = digits.slice(-9);
            const parentsSnap = await usersCol
              .where("role", "==", "parent")
              .get();
            const candidates = parentsSnap.docs.filter((d) => {
              const data = d.data() || {};
              if (data.mergedInto != null) return false;
              const pDigits = normalizePhoneDigits(data.phone);
              return pDigits.length >= 9 && pDigits.endsWith(last9);
            });
            if (candidates.length === 1) {
              matchedDoc = candidates[0];
            }
          }
        }

        if (!matchedDoc) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: `Клієнта з логіном "${rawLogin}" не знайдено або невірний пароль`,
          });
          return;
        }

        const docId = matchedDoc.id;
        const userData = matchedDoc.data() || {};
        const roleLower = String(userData.role || "parent").toLowerCase();
        if (["owner", "superadmin", "admin", "coach"].includes(roleLower)) {
          await recordAuthFailure(rateRef);
          res.status(403).json({
            ok: false,
            error: "Для входу персоналу скористайтесь службовим входом",
          });
          return;
        }

        const secretState = await loadAndMigrateSecret(db, docId, userData, null);
        if (
          !secretState.passwordHash ||
          !verifyPassword(password, secretState.passwordHash)
        ) {
          await recordAuthFailure(rateRef);
          res.status(401).json({ ok: false, error: "Невірний пароль" });
          return;
        }

        await clearAuthFailures(rateRef);
        if (needsPasswordRehash(secretState.passwordHash)) {
          await secretState.secretRef.set(
            {
              userId: docId,
              passwordHash: hashPassword(password),
              updatedAt: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
        }

        const { customToken, claims } = await issueTokenAndSetClaims(
          adminAuth,
          docId,
          userData,
          "parent"
        );
        res.status(200).json({
          ok: true,
          customToken,
          claims,
          user: sanitizeUserPayload(docId, userData),
        });
        return;
      }

      if (action === "syncAuthenticatedSession") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const uid = caller.uid;
        const email = String(
          caller.decoded.email || body.email || ""
        )
          .trim()
          .toLowerCase();
        const phone = String(body.phone || "").trim();
        const name = String(body.name || caller.decoded.name || "Клієнт").trim();
        const avatarUrl = String(body.avatarUrl || caller.decoded.picture || "").trim();
        const assignedBranchId = String(body.branchId || "kyiv").trim() || "kyiv";
        const organizationId = String(body.organizationId || "cityswim").trim();

        const userRef = db.collection("users").doc(uid);
        const userSnap = await userRef.get();
        let mergedData = userSnap.exists ? { ...(userSnap.data() || {}) } : {};

        // Never downgrade a staff document during session sync
        const existingRoleLower = String(mergedData.role || "").toLowerCase();
        if (["superadmin", "owner", "admin", "coach"].includes(existingRoleLower)) {
          const claims = buildRoleClaims(uid, mergedData, existingRoleLower);
          await adminAuth.setCustomUserClaims(uid, claims);
          res.status(200).json({
            ok: true,
            claims,
            user: sanitizeUserPayload(uid, mergedData),
          });
          return;
        }

        const existingSubsSnap = await db
          .collection("subscriptions")
          .where("userId", "==", uid)
          .limit(1)
          .get();
        const hasSubsUnderNewUid = !existingSubsSnap.empty;

        let foundOldUserId = null;
        if (!userSnap.exists || !hasSubsUnderNewUid) {
          // Safe email merge ONLY when Firebase token proves email ownership!
          if (email && isTrustedVerifiedTokenForEmailMerge(caller.decoded)) {
            const emailSnap = await db
              .collection("users")
              .where("email", "==", email)
              .get();
            for (const doc of emailSnap.docs) {
              const d = doc.data() || {};
              const r = String(d.role || "parent").toLowerCase();
              if (doc.id !== uid && d.mergedInto == null && r === "parent") {
                foundOldUserId = doc.id;
                mergedData = { ...d, ...mergedData };
                break;
              }
            }
          }

          // Safe phone merge ONLY for unlinked admin-created parent cards without an email
          const phoneDigits = normalizePhoneDigits(phone);
          if (!foundOldUserId && phoneDigits.length >= 9) {
            const last9 = phoneDigits.slice(-9);
            const parentsSnap = await db
              .collection("users")
              .where("role", "==", "parent")
              .get();
            for (const doc of parentsSnap.docs) {
              if (doc.id === uid) continue;
              const d = doc.data() || {};
              const candDigits = normalizePhoneDigits(d.phone);
              if (
                candDigits.length >= 9 &&
                candDigits.endsWith(last9) &&
                canAutoMergeByUnverifiedPhone(d, email)
              ) {
                foundOldUserId = doc.id;
                mergedData = { ...d, ...mergedData };
                break;
              }
            }
          }

          if (foundOldUserId && foundOldUserId !== uid) {
            await migrateLinkedClientDocuments(
              db,
              foundOldUserId,
              uid,
              mergedData
            );
          }
        }

        const postSubsSnap = await db
          .collection("subscriptions")
          .where("userId", "==", uid)
          .limit(1)
          .get();
        const hasAnySubs = !postSubsSnap.empty;

        const existingName = String(mergedData.name || "").trim();
        const effectiveName =
          existingName &&
          !["New User", "Користувач", "Невідомо"].includes(existingName)
            ? existingName
            : name;
        const existingAvatar = String(mergedData.avatarUrl || "").trim();
        const effectiveAvatar =
          existingAvatar && !existingAvatar.includes("ui-avatars.com")
            ? existingAvatar
            : avatarUrl;
        const effectivePhone = phone || String(mergedData.phone || "").trim();
        const effectiveBranchId =
          String(mergedData.branchId || "").trim() || assignedBranchId;
        const effectiveBranchIds = Array.isArray(mergedData.branchIds)
          ? mergedData.branchIds
          : [effectiveBranchId];
        const onboardingCompleted =
          body.onboardingCompleted === true ||
          hasAnySubs ||
          mergedData.onboardingCompleted === true ||
          effectivePhone.length > 0;

        let effectiveLoginId = String(mergedData.loginId || "").trim();
        if (!effectiveLoginId && onboardingCompleted) {
          effectiveLoginId = await allocateNextClientLoginId(db);
        }

        const safeUserData = {
          ...mergedData,
          id: uid,
          name: effectiveName,
          role: "parent",
          avatarUrl: effectiveAvatar,
          ...(email ? { email } : {}),
          ...(effectivePhone ? { phone: effectivePhone } : {}),
          ...(effectiveLoginId ? { loginId: effectiveLoginId } : {}),
          ...(body.age != null ? { age: Number(body.age) } : {}),
          ...(typeof body.swimmingGoal === "string" && body.swimmingGoal.trim()
            ? { swimmingGoal: body.swimmingGoal.trim() }
            : {}),
          ...(typeof body.swimmingLevel === "string" && body.swimmingLevel.trim()
            ? { swimmingLevel: body.swimmingLevel.trim() }
            : {}),
          ...(typeof body.isAdultOnly === "boolean"
            ? { isAdultOnly: body.isAdultOnly }
            : {}),
          branchId: effectiveBranchId,
          branchIds: effectiveBranchIds,
          organizationId:
            String(mergedData.organizationId || "").trim() || organizationId,
          onboardingCompleted,
          ...(foundOldUserId ? { mergedFrom: foundOldUserId } : {}),
          updatedAt: FieldValue.serverTimestamp(),
        };
        delete safeUserData.password;
        delete safeUserData.totpSecret;

        await userRef.set(
          {
            ...safeUserData,
            password: FieldValue.delete(),
            totpSecret: FieldValue.delete(),
          },
          { merge: true }
        );

        const claims = buildRoleClaims(uid, safeUserData, "parent");
        await adminAuth.setCustomUserClaims(uid, claims);

        res.status(200).json({
          ok: true,
          claims,
          mergedFrom: foundOldUserId,
          user: sanitizeUserPayload(uid, safeUserData),
        });
        return;
      }

      if (action === "manageCredentials") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const targetUserId = String(body.targetUserId || "").trim();
        const newLoginId =
          typeof body.loginId === "string"
            ? body.loginId.trim().toLowerCase()
            : null;
        const newPassword =
          typeof body.password === "string" ? body.password.trim() : null;
        const targetRole = String(body.role || "")
          .trim()
          .toLowerCase();
        const targetBranchId = String(body.branchId || "").trim();

        if (!targetUserId) {
          res.status(400).json({ ok: false, error: "Відсутній targetUserId" });
          return;
        }

        const targetRef = db.collection("users").doc(targetUserId);
        const targetSnap = await targetRef.get();
        const existingTarget = targetSnap.exists ? targetSnap.data() || {} : {};
        const effectiveTargetRole =
          String(existingTarget.role || targetRole || "parent").toLowerCase();
        const effectiveTargetBranch =
          targetBranchId || String(existingTarget.branchId || "").trim();

        // Authorization checks
        const isSelf = caller.uid === targetUserId;
        const isOwnerOrSuper =
          caller.role === "owner" || caller.role === "superAdmin";
        const isAllowedBranchAdmin =
          caller.role === "admin" &&
          ["parent", "coach"].includes(effectiveTargetRole) &&
          callerManagesBranch(caller, effectiveTargetBranch);

        if (!isOwnerOrSuper && !isAllowedBranchAdmin && !isSelf) {
          res.status(403).json({
            ok: false,
            error: "Недостатньо прав для зміни облікових даних цього користувача",
          });
          return;
        }

        if (isSelf && !isOwnerOrSuper && !isAllowedBranchAdmin && newLoginId) {
          // Non-staff self-update cannot hijack someone else's loginId
          const curLogin = String(existingTarget.loginId || "")
            .trim()
            .toLowerCase();
          if (curLogin && curLogin !== newLoginId) {
            res.status(403).json({
              ok: false,
              error: "Зміна логіна доступна лише адміністратору",
            });
            return;
          }
        }

        if (newLoginId) {
          const dupSnap = await db
            .collection("users")
            .where("loginId", "==", newLoginId)
            .get();
          const conflict = dupSnap.docs.some((d) => d.id !== targetUserId);
          if (conflict) {
            res.status(409).json({
              ok: false,
              error: `Логін "${newLoginId}" вже зайнятий іншим користувачем`,
            });
            return;
          }
        }

        const secretUpdates = {
          userId: targetUserId,
          updatedAt: FieldValue.serverTimestamp(),
        };
        if (newPassword && newPassword !== "••••••") {
          secretUpdates.passwordHash = hashPassword(newPassword);
        }

        const batch = db.batch();
        batch.set(
          db.collection("user_secrets").doc(targetUserId),
          secretUpdates,
          { merge: true }
        );

        const userUpdates = {
          password: FieldValue.delete(),
          totpSecret: FieldValue.delete(),
          updatedAt: FieldValue.serverTimestamp(),
        };
        if (newLoginId) {
          userUpdates.loginId = newLoginId;
        }
        batch.set(targetRef, userUpdates, { merge: true });

        if (effectiveTargetRole === "coach") {
          const coachUpdates = {
            password: FieldValue.delete(),
            totpSecret: FieldValue.delete(),
            updatedAt: FieldValue.serverTimestamp(),
          };
          if (newLoginId) coachUpdates.loginId = newLoginId;
          batch.set(
            db.collection("coaches").doc(targetUserId),
            coachUpdates,
            { merge: true }
          );
        }

        await batch.commit();

        // Refresh custom claims if Auth user already exists
        try {
          await adminAuth.getUser(targetUserId);
          const mergedForClaims = {
            ...existingTarget,
            ...(targetBranchId ? { branchId: targetBranchId } : {}),
            ...(Array.isArray(body.branchIds)
              ? { branchIds: body.branchIds }
              : {}),
            role: existingTarget.role || targetRole || "parent",
          };
          await adminAuth.setCustomUserClaims(
            targetUserId,
            buildRoleClaims(targetUserId, mergedForClaims, effectiveTargetRole)
          );
        } catch (_) {}

        res.status(200).json({ ok: true });
        return;
      }

      if (action === "manageStaffTotp") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const staffId = String(body.staffId || "").trim();
        const subAction = String(body.subAction || "getOrInit").trim();
        if (!staffId) {
          res.status(400).json({ ok: false, error: "Відсутній staffId" });
          return;
        }

        const staffUserSnap = await db.collection("users").doc(staffId).get();
        const staffData = staffUserSnap.exists ? staffUserSnap.data() || {} : {};
        const staffRole = String(
          staffData.role || body.role || "coach"
        ).toLowerCase();
        const staffBranch = String(staffData.branchId || "").trim();

        const isOwnerOrSuper =
          caller.role === "owner" || caller.role === "superAdmin";
        const isSelfStaff =
          caller.uid === staffId &&
          ["owner", "superAdmin", "admin", "coach"].includes(caller.role);
        const isAdminForCoach =
          caller.role === "admin" &&
          staffRole === "coach" &&
          callerManagesBranch(caller, staffBranch);

        if (!isOwnerOrSuper && !isSelfStaff && !isAdminForCoach) {
          res.status(403).json({
            ok: false,
            error: "Недостатньо прав для керування 2FA цього співробітника",
          });
          return;
        }

        const coachSnap =
          staffRole === "coach"
            ? await db.collection("coaches").doc(staffId).get()
            : null;
        const secretState = await loadAndMigrateSecret(
          db,
          staffId,
          staffData,
          coachSnap?.exists ? coachSnap.data() || {} : null
        );

        const effectiveLogin =
          String(staffData.loginId || body.loginId || staffId).trim() || staffId;
        const displayName =
          String(staffData.name || body.displayName || effectiveLogin).trim();

        if (subAction === "reset") {
          const freshSecret = generateBase32Secret(32);
          const batch = db.batch();
          batch.set(
            secretState.secretRef,
            {
              userId: staffId,
              totpSecret: freshSecret,
              totpEnabled: false,
              updatedAt: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
          batch.set(
            db.collection("users").doc(staffId),
            {
              totpEnabled: false,
              totpSecret: FieldValue.delete(),
              password: FieldValue.delete(),
            },
            { merge: true }
          );
          if (staffRole === "coach") {
            batch.set(
              db.collection("coaches").doc(staffId),
              {
                totpEnabled: false,
                totpSecret: FieldValue.delete(),
                password: FieldValue.delete(),
              },
              { merge: true }
            );
          }
          await batch.commit();

          res.status(200).json({
            ok: true,
            userId: staffId,
            loginId: effectiveLogin,
            displayName,
            role: staffRole,
            totpEnabled: false,
            secret: freshSecret,
            otpAuthUri: buildOtpAuthUri({
              accountName: effectiveLogin,
              secret: freshSecret,
            }),
          });
          return;
        }

        let currentSecret = secretState.totpSecret;
        let currentEnabled = Boolean(secretState.totpEnabled);
        if (!currentSecret) {
          currentSecret = generateBase32Secret(32);
          currentEnabled = false;
          await secretState.secretRef.set(
            {
              userId: staffId,
              totpSecret: currentSecret,
              totpEnabled: false,
              updatedAt: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
        }

        if (subAction === "activate") {
          const code = String(body.totpCode || "").replace(/\D/g, "");
          if (!verifyTotpCode(code, currentSecret)) {
            res.status(400).json({
              ok: false,
              error: "Невірний 6-значний код підтвердження Google Authenticator",
            });
            return;
          }
          currentEnabled = true;
          const batch = db.batch();
          batch.set(
            secretState.secretRef,
            { totpEnabled: true, updatedAt: FieldValue.serverTimestamp() },
            { merge: true }
          );
          batch.set(
            db.collection("users").doc(staffId),
            { totpEnabled: true, totpSecret: FieldValue.delete() },
            { merge: true }
          );
          if (staffRole === "coach") {
            batch.set(
              db.collection("coaches").doc(staffId),
              { totpEnabled: true, totpSecret: FieldValue.delete() },
              { merge: true }
            );
          }
          await batch.commit();
        }

        res.status(200).json({
          ok: true,
          userId: staffId,
          loginId: effectiveLogin,
          displayName,
          role: staffRole,
          totpEnabled: currentEnabled,
          secret: currentSecret,
          otpAuthUri: buildOtpAuthUri({
            accountName: effectiveLogin,
            secret: currentSecret,
          }),
        });
        return;
      }

      if (action === "inviteFamilyPartner") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const rawPhone = String(body.rawPhone || "").trim();
        const inviteCode = String(body.inviteCode || "").trim();
        const cleanDigits = normalizePhoneDigits(rawPhone);
        if (cleanDigits.length < 9 || !inviteCode) {
          res.status(400).json({
            ok: false,
            errorCode: "invalid_phone",
            error: "Некоректний номер телефону партнера",
          });
          return;
        }
        const last9 = cleanDigits.slice(-9);
        const parentsSnap = await db
          .collection("users")
          .where("role", "==", "parent")
          .get();
        let targetDoc = null;
        for (const doc of parentsSnap.docs) {
          const d = doc.data() || {};
          if (d.mergedInto != null) continue;
          const pDigits = normalizePhoneDigits(d.phone);
          if (pDigits.length >= 9 && pDigits.endsWith(last9)) {
            targetDoc = doc;
            break;
          }
        }
        if (!targetDoc) {
          res.status(404).json({
            ok: false,
            errorCode: "not_found",
            error: "Користувача з таким номером телефону не знайдено",
          });
          return;
        }
        if (targetDoc.id === caller.uid) {
          res.status(400).json({
            ok: false,
            errorCode: "self_invite",
            error: "Не можна надіслати запрошення самому собі",
          });
          return;
        }

        const targetData = targetDoc.data() || {};
        const targetUserName =
          String(targetData.name || "Клієнт").trim() || "Клієнт";
        const partnerFamSnap = await db
          .collection("families")
          .where("parentIds", "array-contains", targetDoc.id)
          .limit(1)
          .get();
        if (!partnerFamSnap.empty) {
          const pFam = partnerFamSnap.docs[0].data() || {};
          if (Array.isArray(pFam.parentIds) && pFam.parentIds.length >= 2) {
            res.status(409).json({
              ok: false,
              errorCode: "already_in_family",
              targetUserName,
              error: `${targetUserName} вже перебуває в іншій сім'ї`,
            });
            return;
          }
        }

        const senderName =
          String(caller.userData?.name || body.senderName || "Партнер").trim();
        await db.collection("notifications").add({
          userId: targetDoc.id,
          title: String(body.title || "Сімейне запрошення"),
          message: String(
            body.message || `${senderName} запрошує вас у сімейний акаунт`
          ),
          timestamp: FieldValue.serverTimestamp(),
          icon: "heartHandshake",
          iconColor: 0xff10b981,
          actionType: "family_invite",
          inviteCode,
          senderId: caller.uid,
          senderName,
          status: "pending",
        });

        res.status(200).json({
          ok: true,
          targetUserId: targetDoc.id,
          targetUserName,
        });
        return;
      }

      if (action === "graduateChildToAdult") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const childId = String(body.childId || "").trim();
        const cleanPhone = String(body.cleanPhone || "").trim();
        const rawPassword = String(body.password || "1").trim() || "1";
        const transferRemainingSubscriptions =
          body.transferRemainingSubscriptions !== false;

        const digits = normalizePhoneDigits(cleanPhone);
        if (!childId || digits.length < 9) {
          res.status(400).json({
            ok: false,
            error: "Некоректні дані для випуску у дорослий акаунт",
          });
          return;
        }

        const childRef = db.collection("children").doc(childId);
        const childSnap = await childRef.get();
        if (!childSnap.exists) {
          res.status(404).json({ ok: false, error: "Профіль дитини не знайдено" });
          return;
        }
        const childData = childSnap.data() || {};
        const childParentIds = Array.isArray(childData.parentIds)
          ? childData.parentIds
          : childData.parentId
            ? [childData.parentId]
            : [];

        const isStaffAllowed =
          caller.role === "owner" ||
          caller.role === "superAdmin" ||
          (caller.role === "admin" &&
            callerManagesBranch(caller, String(childData.branchId || "")));
        const isParentOwner =
          childData.parentId === caller.uid ||
          childParentIds.includes(caller.uid);

        if (!isStaffAllowed && !isParentOwner) {
          res.status(403).json({
            ok: false,
            error: "Недостатньо прав для випуску цього профілю дитини",
          });
          return;
        }

        const last9 = digits.slice(-9);
        const parentsSnap = await db
          .collection("users")
          .where("role", "==", "parent")
          .get();
        let existingUserDoc = null;
        for (const d of parentsSnap.docs) {
          const uData = d.data() || {};
          const pDigits = normalizePhoneDigits(uData.phone);
          if (!existingUserDoc && pDigits.length >= 9 && pDigits.endsWith(last9)) {
            existingUserDoc = d;
            break;
          }
        }

        let targetUserId;
        let assignedLoginId;
        const batch = db.batch();

        if (existingUserDoc) {
          const exData = existingUserDoc.data() || {};
          const exRole = String(exData.role || "parent").toLowerCase();
          if (
            exRole !== "parent" ||
            exData.graduatedFromChildId !== childId
          ) {
            res.status(409).json({
              ok: false,
              error: "Цей номер телефону вже закріплений за іншим користувачем",
            });
            return;
          }
          targetUserId = existingUserDoc.id;
          assignedLoginId =
            String(exData.loginId || "").trim() ||
            (await allocateNextClientLoginId(db));
          batch.set(
            db.collection("users").doc(targetUserId),
            {
              loginId: assignedLoginId,
              isAdultOnly: true,
              graduatedFromChildId: childId,
              graduatedAt: FieldValue.serverTimestamp(),
              branchId: exData.branchId || childData.branchId || "kyiv",
              organizationId:
                exData.organizationId || childData.organizationId || "cityswim",
              password: FieldValue.delete(),
            },
            { merge: true }
          );
        } else {
          assignedLoginId = await allocateNextClientLoginId(db);
          const newUserRef = db.collection("users").doc();
          targetUserId = newUserRef.id;
          const childName = String(childData.name || "Adult").trim();
          const parts = childName.split(/\s+/).filter(Boolean);
          const initials = parts.length
            ? parts.length > 1
              ? `${parts[0][0]}+${parts[1][0]}`
              : parts[0][0]
            : "Adult";
          batch.set(newUserRef, {
            id: targetUserId,
            name: childName,
            role: "parent",
            phone: cleanPhone,
            loginId: assignedLoginId,
            branchId: childData.branchId || "kyiv",
            branchIds: [childData.branchId || "kyiv"],
            organizationId: childData.organizationId || "cityswim",
            avatarUrl: `https://ui-avatars.com/api/?name=${encodeURIComponent(
              initials
            )}&background=0284c7&color=ffffff`,
            isAdultOnly: true,
            graduatedFromChildId: childId,
            graduatedAt: FieldValue.serverTimestamp(),
            createdAt: FieldValue.serverTimestamp(),
            onboardingCompleted: true,
            ...(childData.age != null ? { age: childData.age } : {}),
            ...(childData.birthDate != null
              ? { birthDate: childData.birthDate }
              : {}),
          });
        }

        batch.set(
          db.collection("user_secrets").doc(targetUserId),
          {
            userId: targetUserId,
            passwordHash: hashPassword(rawPassword),
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );

        let totalTransferredClasses = 0;
        let lastCreatedAdultSubId = null;
        if (transferRemainingSubscriptions && childParentIds.length > 0) {
          const famChildrenSnap = await db
            .collection("children")
            .where("parentId", "in", childParentIds.slice(0, 10))
            .get();
          const familyChildrenCount = famChildrenSnap.size;
          const targetChildName = String(childData.name || "")
            .trim()
            .toLowerCase();

          const subsSnap = await db
            .collection("subscriptions")
            .where("userId", "in", childParentIds.slice(0, 10))
            .where("isActive", "==", true)
            .get();

          for (const doc of subsSnap.docs) {
            const subData = doc.data() || {};
            const remaining = Number(subData.remainingClasses || 0);
            if (remaining <= 0) continue;
            const subOwner = String(subData.ownerName || "")
              .trim()
              .toLowerCase();
            const belongs =
              subOwner === targetChildName ||
              (subOwner === "всі" && familyChildrenCount <= 1);
            if (!belongs) continue;

            const serviceName = String(subData.serviceName || "").toLowerCase();
            const isSplit =
              serviceName.includes("спліт") || serviceName.includes("split");
            const isAdult =
              serviceName.includes("доросл") || serviceName.includes("adult");
            if (!isSplit && !isAdult) {
              const isIndiv =
                serviceName.includes("індивідуал") ||
                serviceName.includes("персон");
              const newSubRef = db.collection("subscriptions").doc();
              lastCreatedAdultSubId = newSubRef.id;
              batch.set(newSubRef, {
                id: newSubRef.id,
                userId: targetUserId,
                totalClasses: remaining,
                remainingClasses: remaining,
                purchaseDate: FieldValue.serverTimestamp(),
                expiryDate: subData.expiryDate || null,
                isActive: true,
                ownerName: String(childData.name || "").trim(),
                serviceName: isIndiv
                  ? "Індивідуальні заняття (дорослі)"
                  : "Групові заняття (дорослі 16+)",
                branchId:
                  subData.branchId || childData.branchId || "kyiv",
                organizationId:
                  subData.organizationId ||
                  childData.organizationId ||
                  "cityswim",
                transferredFromChildId: childId,
                transferredFromSubscriptionId: doc.id,
              });
              batch.update(doc.ref, {
                remainingClasses: 0,
                isActive: false,
                transferredToUserId: targetUserId,
                transferredAt: FieldValue.serverTimestamp(),
              });
              totalTransferredClasses += remaining;
            }
          }
        }

        const enrolledClassesSnap = await db
          .collection("classes")
          .where("enrolledChildIds", "array-contains", childId)
          .get();
        for (const clsDoc of enrolledClassesSnap.docs) {
          const clsData = clsDoc.data() || {};
          const enrolled = Array.isArray(clsData.enrolledChildIds)
            ? [...clsData.enrolledChildIds]
            : [];
          const eIdx = enrolled.indexOf(childId);
          if (eIdx !== -1) {
            if (!enrolled.includes(targetUserId)) {
              enrolled[eIdx] = targetUserId;
            } else {
              enrolled.splice(eIdx, 1);
            }
          }
          const attended = Array.isArray(clsData.attendedChildIds)
            ? [...clsData.attendedChildIds]
            : [];
          const aIdx = attended.indexOf(childId);
          if (aIdx !== -1) {
            if (!attended.includes(targetUserId)) {
              attended[aIdx] = targetUserId;
            } else {
              attended.splice(aIdx, 1);
            }
          }
          const clsUpdates = {
            enrolledChildIds: enrolled,
            attendedChildIds: attended,
          };
          if (
            clsData.bookedSubscriptions &&
            typeof clsData.bookedSubscriptions === "object" &&
            clsData.bookedSubscriptions[childId]
          ) {
            const nextBooked = { ...clsData.bookedSubscriptions };
            nextBooked[targetUserId] =
              lastCreatedAdultSubId || nextBooked[childId];
            delete nextBooked[childId];
            clsUpdates.bookedSubscriptions = nextBooked;
          }
          batch.update(clsDoc.ref, clsUpdates);
        }

        batch.set(db.collection("graduated_children").doc(childId), {
          ...childData,
          graduatedUserId: targetUserId,
          graduatedToUserId: targetUserId,
          graduatedPhone: cleanPhone,
          transferredClassesCount: totalTransferredClasses,
          createdAdultSubscriptionId: lastCreatedAdultSubId,
          graduatedAt: FieldValue.serverTimestamp(),
        });
        batch.delete(childRef);

        await batch.commit();
        res.status(200).json({
          ok: true,
          targetUserId,
          assignedLoginId,
          totalTransferredClasses,
        });
        return;
      }

      if (action === "allocateClientLoginId") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        if (!["owner", "superAdmin", "admin"].includes(caller.role)) {
          res.status(403).json({
            ok: false,
            error: "Генерація логіна клієнта доступна лише адміністрації",
          });
          return;
        }
        const loginId = await allocateNextClientLoginId(db);
        res.status(200).json({ ok: true, loginId });
        return;
      }

      res.status(400).json({ ok: false, error: `Unknown action: ${action}` });
    } catch (err) {
      const code = Number(err?.statusCode) || 500;
      console.error(`authGateway(${action}) error:`, err);
      res.status(code).json({
        ok: false,
        error: err?.message || "Внутрішня помилка сервера авторизації",
      });
    }
  }
);

module.exports = {
  authGateway,
  authTestHelpers: {
    hashPassword,
    verifyPassword,
    needsPasswordRehash,
    generateBase32Secret,
    verifyTotpCode,
    buildOtpAuthUri,
    canAutoMergeByUnverifiedPhone,
    isTrustedVerifiedTokenForEmailMerge,
    buildRoleClaims,
    extractMaxClientLoginNumber,
    allocateNextClientLoginId,
  },
};
