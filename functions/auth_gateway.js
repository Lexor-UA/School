const { onRequest } = require("firebase-functions/v2/https");
const { getAuth } = require("firebase-admin/auth");
const {
  getFirestore,
  FieldValue,
} = require("firebase-admin/firestore");
const crypto = require("crypto");

const REGION = "europe-west1";
const CORS_ALLOWLIST = [
  "https://cityswim.app",
  "https://www.cityswim.app",
  "https://city-swim.web.app",
  "https://city-swim.firebaseapp.com",
  /^https?:\/\/localhost(:\d+)?$/,
  /^https?:\/\/127\.0\.0\.1(:\d+)?$/,
];
const LEGACY_PASSWORD_SALT = "city_swim_salt_2026_x9";
const PASSWORD_HASH_PREFIX = "sha256$";
const SCRYPT_HASH_PREFIX = "scrypt$";
const SCRYPT_PARAMS = { N: 16384, r: 8, p: 1, keylen: 64 };
const MIN_PASSWORD_LENGTH = 8;
const BASE32_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
const RATE_LIMIT_WINDOW_MS = 10 * 60 * 1000;
const RATE_LIMIT_MAX_FAILURES = 10;
const ACCOUNT_LOCKOUT_WINDOW_MS = 15 * 60 * 1000;
const ACCOUNT_LOCKOUT_MAX_FAILURES = 12;

function generateSaltHex(byteLength = 16) {
  return crypto.randomBytes(byteLength).toString("hex");
}

function generateSecureTemporaryPassword(length = 10) {
  return crypto
    .randomBytes(Math.max(8, length))
    .toString("base64url")
    .replace(/[^A-Za-z0-9]/g, "A")
    .slice(0, Math.max(8, length));
}

function computeSaltedDigest(salt, cleanPassword) {
  return crypto
    .createHash("sha256")
    .update(`${salt}:${cleanPassword}`, "utf8")
    .digest("hex");
}

function deriveScryptHex(
  cleanPassword,
  salt,
  {
    N = SCRYPT_PARAMS.N,
    r = SCRYPT_PARAMS.r,
    p = SCRYPT_PARAMS.p,
    keylen = SCRYPT_PARAMS.keylen,
  } = {}
) {
  return crypto
    .scryptSync(cleanPassword, salt, keylen, { N, r, p })
    .toString("hex");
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
  const derivedHex = deriveScryptHex(clean, salt, SCRYPT_PARAMS);
  return `${SCRYPT_HASH_PREFIX}${SCRYPT_PARAMS.N}$${SCRYPT_PARAMS.r}$${SCRYPT_PARAMS.p}$${salt}$${derivedHex}`;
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

function isScryptHash(value) {
  if (typeof value !== "string" || !value.startsWith(SCRYPT_HASH_PREFIX)) {
    return false;
  }
  const parts = value.split("$");
  if (parts.length !== 6) return false;
  const n = Number(parts[1]);
  const r = Number(parts[2]);
  const p = Number(parts[3]);
  const salt = parts[4];
  const digest = parts[5];
  return (
    Number.isInteger(n) &&
    n >= 1024 &&
    Number.isInteger(r) &&
    r >= 1 &&
    Number.isInteger(p) &&
    p >= 1 &&
    salt.length >= 8 &&
    /^[0-9a-fA-F]{64,}$/.test(digest)
  );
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

  if (isScryptHash(cleanStored)) {
    if (cleanInput === cleanStored) return false;
    const parts = cleanStored.split("$");
    const N = Number(parts[1]);
    const r = Number(parts[2]);
    const p = Number(parts[3]);
    const salt = parts[4];
    const expectedDigest = parts[5].toLowerCase();
    const keylen = Math.floor(expectedDigest.length / 2);
    if (keylen < 32) return false;
    const actualDigest = deriveScryptHex(cleanInput, salt, {
      N,
      r,
      p,
      keylen,
    }).toLowerCase();
    return constantTimeStringEqual(actualDigest, expectedDigest);
  }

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

  return false;
}

function needsPasswordRehash(storedCredential) {
  if (!storedCredential || typeof storedCredential !== "string") return true;
  return !isScryptHash(storedCredential.trim());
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

function findMatchedTotpStep(
  inputCode,
  base32Secret,
  { nowMs = Date.now(), window = 1, periodSeconds = 30, digits = 6 } = {}
) {
  const cleanCode = String(inputCode || "").replace(/\D/g, "");
  if (cleanCode.length !== digits) return null;
  const cleanSecret = String(base32Secret || "")
    .replace(/[^A-Za-z2-7]/g, "")
    .toUpperCase();
  if (!cleanSecret) return null;

  const currentCounter = Math.floor(nowMs / 1000 / periodSeconds);
  for (let offset = -window; offset <= window; offset++) {
    const step = currentCounter + offset;
    const candidate = generateHotpCode(cleanSecret, step, digits);
    if (candidate && constantTimeStringEqual(cleanCode, candidate)) {
      return step;
    }
  }
  return null;
}

function verifyTotpCode(inputCode, base32Secret, options = {}) {
  return findMatchedTotpStep(inputCode, base32Secret, options) !== null;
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
  copy.id = String(docId || copy.id || "").trim();
  return copy;
}

function generateFamilyInviteCode() {
  const num = 100000 + crypto.randomInt(900000);
  return `FAM-${num}`;
}

function normalizeFamilyInviteCode(rawCode) {
  let clean = String(rawCode || "")
    .trim()
    .toUpperCase()
    .replace(/\s+/g, "");
  if (!clean) return "";
  if (!clean.startsWith("FAM-")) {
    if (clean.startsWith("FAM")) {
      clean = `FAM-${clean.slice(3).replace(/-/g, "")}`;
    } else {
      clean = `FAM-${clean}`;
    }
  }
  return clean;
}

function serializeFamilyPayload(docId, data) {
  const raw = data || {};
  let createdAtIso = new Date().toISOString();
  if (raw.createdAt && typeof raw.createdAt.toDate === "function") {
    createdAtIso = raw.createdAt.toDate().toISOString();
  } else if (typeof raw.createdAt === "string" && raw.createdAt.trim()) {
    createdAtIso = raw.createdAt.trim();
  }
  return {
    id: docId,
    primaryParentId: String(raw.primaryParentId || ""),
    parentIds: Array.isArray(raw.parentIds)
      ? raw.parentIds.map((x) => String(x))
      : [],
    parentNames:
      raw.parentNames && typeof raw.parentNames === "object"
        ? raw.parentNames
        : {},
    parentPhones:
      raw.parentPhones && typeof raw.parentPhones === "object"
        ? raw.parentPhones
        : {},
    inviteCode: String(raw.inviteCode || ""),
    createdAt: createdAtIso,
    organizationId: String(raw.organizationId || "cityswim"),
    branchId: String(raw.branchId || "kyiv"),
  };
}

function normalizePhoneDigits(raw) {
  return String(raw || "").replace(/\D/g, "");
}

function isSyntheticLegacyShadowUser(data) {
  if (!data || typeof data !== "object") return false;
  const aliasOf = String(data.aliasOf || "").trim();
  if (aliasOf.length > 0) return true;
  const email = String(data.email || "")
    .trim()
    .toLowerCase();
  return email.endsWith("@cityswim.app");
}

function pickBestClientDoc(docs) {
  if (!Array.isArray(docs) || docs.length === 0) return null;
  const active = docs.filter((d) => {
    const data = typeof d?.data === "function" ? d.data() : d?.data;
    return (data || {}).mergedInto == null;
  });
  if (active.length === 0) return null;
  const canonical = active.find((d) => {
    const data = typeof d?.data === "function" ? d.data() : d?.data;
    return !isSyntheticLegacyShadowUser(data);
  });
  return canonical || active[0];
}

function buildExactPhoneLookupVariants(rawLogin) {
  const trimmed = String(rawLogin || "").trim();
  const digits = normalizePhoneDigits(trimmed);
  if (digits.length < 3) return [];
  const set = new Set();
  if (trimmed) set.add(trimmed);
  set.add(digits);
  set.add(`+${digits}`);
  if (digits.startsWith("0") && digits.length >= 9) {
    set.add(`+38${digits}`);
    set.add(`+43${digits.slice(1)}`);
  }
  return Array.from(set).slice(0, 10);
}

function calculateChildAgeFromBirthDate(birthDateIso, nowDate = new Date()) {
  if (!birthDateIso) return null;
  const parsed = new Date(birthDateIso);
  if (Number.isNaN(parsed.getTime())) return null;
  let years = nowDate.getUTCFullYear() - parsed.getUTCFullYear();
  const nowMonth = nowDate.getUTCMonth();
  const birthMonth = parsed.getUTCMonth();
  if (
    nowMonth < birthMonth ||
    (nowMonth === birthMonth && nowDate.getUTCDate() < parsed.getUTCDate())
  ) {
    years -= 1;
  }
  return years >= 0 ? years : 0;
}

function evaluateChildDeletionCleanup(childId, classes, nowDate = new Date()) {
  const nowMs = nowDate.getTime();
  const classMutations = [];
  const preservedHistoricalClassIds = [];
  const refundsBySubId = {};

  for (const cls of classes || []) {
    const enrolled = Array.isArray(cls.enrolledChildIds)
      ? cls.enrolledChildIds.map((x) => String(x))
      : [];
    const attended = Array.isArray(cls.attendedChildIds)
      ? cls.attendedChildIds.map((x) => String(x))
      : [];
    const isEnrolled = enrolled.includes(childId);
    const isAttended = attended.includes(childId);
    if (!isEnrolled && !isAttended) continue;

    let startMs = null;
    if (cls.startTime && typeof cls.startTime.toDate === "function") {
      startMs = cls.startTime.toDate().getTime();
    } else if (cls.startTime instanceof Date) {
      startMs = cls.startTime.getTime();
    } else if (typeof cls.startTime === "string" && cls.startTime.trim()) {
      const parsed = Date.parse(cls.startTime);
      if (!Number.isNaN(parsed)) startMs = parsed;
    }
    const isFutureClass = startMs == null || startMs > nowMs;

    if (!isFutureClass || isAttended) {
      preservedHistoricalClassIds.push(String(cls.classId || ""));
      continue;
    }

    const updatedEnrolled = enrolled.filter((id) => id !== childId);
    const updatedAttended = [...attended];
    const updatedBooked = {};
    if (cls.bookedSubscriptions && typeof cls.bookedSubscriptions === "object") {
      for (const [k, v] of Object.entries(cls.bookedSubscriptions)) {
        updatedBooked[String(k)] = String(v);
      }
    }
    const bookedSubId = String(updatedBooked[childId] || "").trim();
    delete updatedBooked[childId];

    if (bookedSubId) {
      const titleLower = String(cls.title || "").toLowerCase();
      const isSplitClass =
        titleLower.includes("спліт") || titleLower.includes("split");
      if (isSplitClass) {
        const partnerStillBooked = updatedEnrolled.some(
          (otherId) => String(updatedBooked[otherId] || "").trim() === bookedSubId
        );
        if (!partnerStillBooked) {
          refundsBySubId[bookedSubId] = (refundsBySubId[bookedSubId] || 0) + 1;
        }
      } else {
        refundsBySubId[bookedSubId] = (refundsBySubId[bookedSubId] || 0) + 1;
      }
    }

    const isCustomBooking =
      cls.isCustomBooking === true || cls.createdByRole === "parent";

    classMutations.push({
      classId: String(cls.classId || ""),
      deleteClass: updatedEnrolled.length === 0 && isCustomBooking,
      updatedEnrolledChildIds: updatedEnrolled,
      updatedAttendedChildIds: updatedAttended,
      updatedBookedSubscriptions: updatedBooked,
    });
  }

  return {
    classMutations,
    preservedHistoricalClassIds,
    refundsBySubId,
  };
}

function resolveOnboardingProfileFields({
  mergedData,
  body,
  fallbackName,
  fallbackAvatarUrl,
  assignedBranchId,
  organizationId,
  hasAnySubs,
  foundOldUserId,
}) {
  const safeMerged = mergedData && typeof mergedData === "object" ? mergedData : {};
  const safeBody = body && typeof body === "object" ? body : {};
  const isExplicitOnboardingSubmit = safeBody.onboardingCompleted === true;
  const genericPlaceholders = [
    "New User",
    "Користувач",
    "Невідомо",
    "Клієнт",
    "Client",
    "User",
    "Apple User",
    "Користувач Apple",
  ];

  const existingName = String(safeMerged.name || "").trim();
  const submittedName = String(safeBody.name || "").trim();
  const effectiveName =
    isExplicitOnboardingSubmit &&
    submittedName &&
    !genericPlaceholders.includes(submittedName)
      ? submittedName
      : existingName && !genericPlaceholders.includes(existingName)
      ? existingName
      : String(fallbackName || "Клієнт").trim();

  const existingAvatar = String(safeMerged.avatarUrl || "").trim();
  const effectiveAvatar =
    existingAvatar && !existingAvatar.includes("ui-avatars.com")
      ? existingAvatar
      : String(fallbackAvatarUrl || "").trim();

  const submittedPhone = String(safeBody.phone || "").trim();
  const effectivePhone = submittedPhone || String(safeMerged.phone || "").trim();

  const explicitBranchId = String(safeBody.branchId || "").trim();
  const existingBranchId = String(safeMerged.branchId || "").trim();
  const canOverrideDraftBranch =
    isExplicitOnboardingSubmit &&
    explicitBranchId.length > 0 &&
    !hasAnySubs &&
    !foundOldUserId &&
    safeMerged.onboardingCompleted !== true;

  const effectiveBranchId = canOverrideDraftBranch
    ? explicitBranchId
    : existingBranchId || assignedBranchId || "kyiv";

  let effectiveBranchIds;
  if (canOverrideDraftBranch) {
    effectiveBranchIds = [effectiveBranchId];
  } else if (Array.isArray(safeMerged.branchIds) && safeMerged.branchIds.length > 0) {
    const cleanIds = safeMerged.branchIds
      .map((x) => String(x || "").trim())
      .filter((x) => x.length > 0);
    if (!cleanIds.includes(effectiveBranchId)) {
      cleanIds.push(effectiveBranchId);
    }
    effectiveBranchIds = cleanIds;
  } else {
    effectiveBranchIds = [effectiveBranchId];
  }

  const explicitOrgId = String(safeBody.organizationId || "").trim();
  const existingOrgId = String(safeMerged.organizationId || "").trim();
  const effectiveOrganizationId = canOverrideDraftBranch && explicitOrgId
    ? explicitOrgId
    : existingOrgId || organizationId || "cityswim";

  const onboardingCompleted =
    isExplicitOnboardingSubmit ||
    Boolean(hasAnySubs) ||
    safeMerged.onboardingCompleted === true ||
    effectivePhone.length > 0;

  return {
    effectiveName,
    effectiveAvatar,
    effectivePhone,
    effectiveBranchId,
    effectiveBranchIds,
    effectiveOrganizationId,
    onboardingCompleted,
  };
}

function normalizeOnboardingChildrenInput(body) {
  const safeBody = body && typeof body === "object" ? body : {};
  if (safeBody.isAdultOnly === true) {
    return [];
  }

  const rawList = [];
  if (Array.isArray(safeBody.children) && safeBody.children.length > 0) {
    for (const entry of safeBody.children) {
      if (entry && typeof entry === "object") {
        rawList.push(entry);
      }
    }
  } else if (
    typeof safeBody.childName === "string" &&
    safeBody.childName.trim().length > 0
  ) {
    rawList.push({
      name: safeBody.childName.trim(),
      age: safeBody.childAge,
    });
  }

  const normalized = [];
  const seenNames = new Set();
  for (const raw of rawList) {
    const cName = String(raw.name || "").trim();
    if (!cName) continue;
    const lowerName = cName.toLowerCase();
    if (seenNames.has(lowerName)) continue;
    seenNames.add(lowerName);

    let parsedAge = null;
    if (raw.age != null && String(raw.age).trim() !== "") {
      const n = Number(raw.age);
      if (Number.isFinite(n)) {
        parsedAge = Math.max(0, Math.min(15, Math.floor(n)));
      }
    }

    const cGoal = typeof raw.goal === "string" ? raw.goal.trim() : "";
    let notes = typeof raw.notes === "string" ? raw.notes.trim() : "";
    if (!notes) {
      if (parsedAge != null && cGoal) {
        notes = `Вік: ${parsedAge} • Ціль: ${cGoal}`;
      } else if (cGoal) {
        notes = `Ціль: ${cGoal}`;
      } else if (parsedAge != null) {
        notes = `Вік: ${parsedAge}`;
      }
    }

    const colorHex =
      typeof raw.colorHex === "string" && raw.colorHex.trim()
        ? raw.colorHex.trim()
        : "0xFF40C4FF";

    normalized.push({
      name: cName,
      age: parsedAge,
      goal: cGoal,
      notes,
      colorHex,
    });
  }

  return normalized;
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
  const isTechnicalPlaceholder =
    existingEmail.startsWith("client.") && existingEmail.endsWith("@cityswim.app");
  if (!existingEmail || isTechnicalPlaceholder) {
    return false;
  }
  return normalizedCurrentEmail.length > 0 && existingEmail === normalizedCurrentEmail;
}

function isTrustedVerifiedTokenForEmailMerge(decodedToken) {
  if (!decodedToken || typeof decodedToken !== "object") return false;
  if (decodedToken.email_verified === true) return true;
  const provider = decodedToken.firebase?.sign_in_provider;
  return provider === "google.com" || provider === "apple.com";
}

function isPrivateOrLoopbackIp(ipStr) {
  const clean = String(ipStr || "").trim().toLowerCase();
  return (
    !clean ||
    clean === "::1" ||
    clean.startsWith("127.") ||
    clean.startsWith("10.") ||
    clean.startsWith("192.168.") ||
    clean.startsWith("fc") ||
    clean.startsWith("fd") ||
    clean === "unknown"
  );
}

function extractClientIp(req) {
  // Prefer req.ip (when proxy-aware) or the rightmost non-internal XFF hop appended by Cloud Run / GFE,
  // avoiding client-spoofed leftmost entries in X-Forwarded-For.
  const xff = String(req.headers?.["x-forwarded-for"] || "");
  if (xff) {
    const parts = xff
      .split(",")
      .map((s) => s.trim())
      .filter((s) => s.length > 0 && s.length <= 64);
    for (let i = parts.length - 1; i >= 0; i--) {
      if (!isPrivateOrLoopbackIp(parts[i])) {
        return parts[i];
      }
    }
    if (parts.length > 0) {
      return parts[parts.length - 1];
    }
  }
  const directIp = String(req.ip || req.socket?.remoteAddress || "").trim();
  return directIp || "unknown";
}

function rateLimitDocId(prefix, rawKey) {
  return crypto
    .createHash("sha256")
    .update(`${prefix}:${String(rawKey || "").toLowerCase()}`, "utf8")
    .digest("hex")
    .slice(0, 40);
}

async function checkRateLimit(db, ip, loginKey) {
  const cleanLogin = String(loginKey || "").trim().toLowerCase();
  const ipRef = db
    .collection("auth_rate_limits")
    .doc(rateLimitDocId("ip", `${ip}:${cleanLogin}`));
  const acctRef = cleanLogin
    ? db.collection("auth_rate_limits").doc(rateLimitDocId("acct", cleanLogin))
    : null;

  const now = Date.now();
  const [ipSnap, acctSnap] = await Promise.all([
    ipRef.get(),
    acctRef ? acctRef.get() : Promise.resolve(null),
  ]);

  if (ipSnap.exists) {
    const data = ipSnap.data() || {};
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

  if (acctSnap && acctSnap.exists) {
    const data = acctSnap.data() || {};
    const windowStart = Number(data.windowStartMs || 0);
    const failures = Number(data.failures || 0);
    if (
      now - windowStart < ACCOUNT_LOCKOUT_WINDOW_MS &&
      failures >= ACCOUNT_LOCKOUT_MAX_FAILURES
    ) {
      const err = new Error(
        "Акаунт тимчасово заблоковано через перевищення ліміту невдалих спроб. Спробуйте пізніше."
      );
      err.statusCode = 429;
      throw err;
    }
  }

  return { ipRef, acctRef };
}

async function incrementRateBucket(rateRef, windowMs) {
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
    if (now - windowStart >= windowMs) {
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

async function recordAuthFailure(rateRefs) {
  if (!rateRefs) return;
  if (rateRefs.ipRef || rateRefs.acctRef) {
    await Promise.all([
      incrementRateBucket(rateRefs.ipRef, RATE_LIMIT_WINDOW_MS),
      incrementRateBucket(rateRefs.acctRef, ACCOUNT_LOCKOUT_WINDOW_MS),
    ]);
    return;
  }
  await incrementRateBucket(rateRefs, RATE_LIMIT_WINDOW_MS);
}

async function clearAuthFailures(rateRefs) {
  if (!rateRefs) return;
  if (rateRefs.ipRef || rateRefs.acctRef) {
    await Promise.all([
      rateRefs.ipRef ? rateRefs.ipRef.delete().catch(() => {}) : Promise.resolve(),
      rateRefs.acctRef ? rateRefs.acctRef.delete().catch(() => {}) : Promise.resolve(),
    ]);
    return;
  }
  await rateRefs.delete().catch(() => {});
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
    passwordHash = isScryptHash(legacyPassword)
      ? legacyPassword
      : isModernSaltedHash(legacyPassword)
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

  const lastUsedTotpStep = Number(secretData.lastUsedTotpStep || 0);
  return {
    passwordHash,
    totpSecret,
    totpEnabled,
    lastUsedTotpStep,
    secretRef,
  };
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
    decoded = await adminAuth.verifyIdToken(idToken, true);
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
  { region: REGION, cors: CORS_ALLOWLIST, invoker: "public" },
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
            error: "Невірний логін або пароль",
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
          res.status(401).json({ ok: false, error: "Невірний логін або пароль" });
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
        const matchedStep = secretState.totpEnabled && secretState.totpSecret
          ? findMatchedTotpStep(totpCode, secretState.totpSecret)
          : null;
        if (matchedStep === null) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний логін або код Google Authenticator",
          });
          return;
        }

        // Prevent TOTP code replay within the 90s validity window
        const replayCheck = await db.runTransaction(async (tx) => {
          const freshSnap = await tx.get(secretState.secretRef);
          const lastUsedStep = Number(freshSnap.data()?.lastUsedTotpStep || 0);
          if (matchedStep <= lastUsedStep) {
            return false;
          }
          tx.set(
            secretState.secretRef,
            {
              lastUsedTotpStep: matchedStep,
              updatedAt: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
          return true;
        });
        if (!replayCheck) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Цей одноразовий код вже використано. Дочекайтеся нового коду.",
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
        const byLogin = await usersCol.where("loginId", "==", login).limit(5).get();
        matchedDoc = pickBestClientDoc(byLogin.docs);

        if (!matchedDoc && login.includes("@") && !login.endsWith("@cityswim.app")) {
          const byEmail = await usersCol.where("email", "==", login).limit(5).get();
          matchedDoc = pickBestClientDoc(byEmail.docs);
        }

        // 2. Exact phone match (supports short/custom test contacts like "0505") or unique last-9 digits match
        const digits = normalizePhoneDigits(rawLogin);
        if (!matchedDoc && digits.length >= 3) {
          const exactPhoneVariants = buildExactPhoneLookupVariants(rawLogin);
          if (exactPhoneVariants.length > 0) {
            const byExactPhone = await usersCol
              .where("phone", "in", exactPhoneVariants)
              .limit(5)
              .get();
            matchedDoc = pickBestClientDoc(byExactPhone.docs);
          }
        }

        if (!matchedDoc && digits.length >= 9) {
          const last9 = digits.slice(-9);
          const parentsSnap = await usersCol
            .where("role", "==", "parent")
            .get();
          const allCandidates = parentsSnap.docs.filter((d) => {
            const data = d.data() || {};
            if (data.mergedInto != null) return false;
            const pDigits = normalizePhoneDigits(data.phone);
            return pDigits.length >= 9 && pDigits.endsWith(last9);
          });
          const nonShadowCandidates = allCandidates.filter(
            (d) => !isSyntheticLegacyShadowUser(d.data() || {})
          );
          if (nonShadowCandidates.length === 1) {
            matchedDoc = nonShadowCandidates[0];
          } else if (nonShadowCandidates.length === 0 && allCandidates.length === 1) {
            matchedDoc = allCandidates[0];
          }
        }

        // Resolve legacy v124 shadow user documents (`aliasOf`) to their canonical client document
        let shadowFallbackDoc = null;
        if (matchedDoc) {
          const aliasTargetId = String(matchedDoc.data()?.aliasOf || "").trim();
          if (aliasTargetId && aliasTargetId !== matchedDoc.id) {
            const canonicalSnap = await usersCol.doc(aliasTargetId).get();
            if (canonicalSnap.exists && canonicalSnap.data()?.mergedInto == null) {
              shadowFallbackDoc = matchedDoc;
              matchedDoc = canonicalSnap;
            }
          }
        }

        if (!matchedDoc) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний логін або пароль",
          });
          return;
        }

        const docId = matchedDoc.id;
        const userData = matchedDoc.data() || {};
        const roleLower = String(userData.role || "parent").toLowerCase();
        if (["owner", "superadmin", "admin", "coach"].includes(roleLower)) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний логін або пароль",
          });
          return;
        }

        let secretState = await loadAndMigrateSecret(db, docId, userData, null);
        if (!secretState.passwordHash && shadowFallbackDoc) {
          const shadowSecret = await loadAndMigrateSecret(
            db,
            shadowFallbackDoc.id,
            shadowFallbackDoc.data() || {},
            null
          );
          if (shadowSecret.passwordHash) {
            secretState = {
              ...shadowSecret,
              secretRef: db.collection("user_secrets").doc(docId),
            };
          }
        }
        if (
          !secretState.passwordHash ||
          !verifyPassword(password, secretState.passwordHash)
        ) {
          await recordAuthFailure(rateRef);
          res.status(401).json({ ok: false, error: "Невірний логін або пароль" });
          return;
        }

        await clearAuthFailures(rateRef);
        if (needsPasswordRehash(secretState.passwordHash) || shadowFallbackDoc) {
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
        let claimableProfileFound = false;
        if (!userSnap.exists || !hasSubsUnderNewUid) {
          // 1. Safe email merge ONLY when Firebase token proves email ownership!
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

          // 2. Phone merge ONLY when phone is cryptographically verified by Firebase Auth token (`decoded.phone_number`),
          // or verified same-email match. Otherwise signal `claimableProfileFound` so user completes Variant A credential verification!
          const verifiedTokenPhoneDigits = normalizePhoneDigits(
            caller.decoded?.phone_number || ""
          );
          const unverifiedPhoneDigits = normalizePhoneDigits(phone);
          const lookupDigits =
            verifiedTokenPhoneDigits.length >= 9
              ? verifiedTokenPhoneDigits
              : unverifiedPhoneDigits;
          if (!foundOldUserId && lookupDigits.length >= 9) {
            const last9 = lookupDigits.slice(-9);
            const parentsSnap = await db
              .collection("users")
              .where("role", "==", "parent")
              .get();
            for (const doc of parentsSnap.docs) {
              if (doc.id === uid) continue;
              const d = doc.data() || {};
              if (d.mergedInto != null) continue;
              const candDigits = normalizePhoneDigits(d.phone);
              if (candDigits.length >= 9 && candDigits.endsWith(last9)) {
                const isVerifiedPhoneMatch = verifiedTokenPhoneDigits.length >= 9;
                const isVerifiedSameEmail = canAutoMergeByUnverifiedPhone(d, email);
                if (isVerifiedPhoneMatch || isVerifiedSameEmail) {
                  foundOldUserId = doc.id;
                  mergedData = { ...d, ...mergedData };
                } else {
                  // Card exists for this phone number, require Variant A credential proof (`claimExistingClientProfile`)
                  claimableProfileFound = true;
                }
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

        const {
          effectiveName,
          effectiveAvatar,
          effectivePhone,
          effectiveBranchId,
          effectiveBranchIds,
          effectiveOrganizationId,
          onboardingCompleted,
        } = resolveOnboardingProfileFields({
          mergedData,
          body,
          fallbackName: name,
          fallbackAvatarUrl: avatarUrl,
          assignedBranchId,
          organizationId,
          hasAnySubs,
          foundOldUserId,
        });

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
          organizationId: effectiveOrganizationId,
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

        const onboardingChildren = normalizeOnboardingChildrenInput(body);
        if (onboardingChildren.length > 0) {
          const existingChildrenSnap = await db
            .collection("children")
            .where("parentId", "==", uid)
            .get();
          const existingNames = new Set();
          for (const cDoc of existingChildrenSnap.docs) {
            const existingChildName = String(cDoc.data()?.name || "")
              .trim()
              .toLowerCase();
            if (existingChildName) {
              existingNames.add(existingChildName);
            }
          }

          const resolvedFamilyId = String(safeUserData.familyId || "").trim();
          let resolvedParentIds = [uid];
          if (resolvedFamilyId) {
            const famSnap = await db
              .collection("families")
              .doc(resolvedFamilyId)
              .get();
            if (famSnap.exists) {
              const famParentIds = Array.isArray(famSnap.data()?.parentIds)
                ? famSnap
                    .data()
                    .parentIds.map((x) => String(x || "").trim())
                    .filter((x) => x.length > 0)
                : [];
              if (famParentIds.length > 0) {
                resolvedParentIds = Array.from(new Set([uid, ...famParentIds]));
              }
            }
          }

          const childrenBatch = db.batch();
          let hasBatchWrites = false;
          for (const childItem of onboardingChildren) {
            if (existingNames.has(childItem.name.toLowerCase())) {
              continue;
            }
            const childRef = db.collection("children").doc();
            const childPayload = {
              id: childRef.id,
              parentId: uid,
              parentIds: resolvedParentIds,
              ...(resolvedFamilyId ? { familyId: resolvedFamilyId } : {}),
              name: childItem.name,
              colorHex: childItem.colorHex,
              notes: childItem.notes,
              branchId: effectiveBranchId,
              organizationId: effectiveOrganizationId,
              ...(childItem.age != null ? { age: childItem.age } : {}),
              ...(childItem.goal ? { goal: childItem.goal } : {}),
              updatedAt: FieldValue.serverTimestamp(),
            };
            childrenBatch.set(childRef, childPayload);
            existingNames.add(childItem.name.toLowerCase());
            hasBatchWrites = true;
          }
          if (hasBatchWrites) {
            await childrenBatch.commit();
          }
        }

        const claims = buildRoleClaims(uid, safeUserData, "parent");
        await adminAuth.setCustomUserClaims(uid, claims);

        res.status(200).json({
          ok: true,
          claims,
          mergedFrom: foundOldUserId,
          claimableProfileFound,
          childrenSaved: true,
          user: sanitizeUserPayload(uid, safeUserData),
        });
        return;
      }

      if (action === "claimExistingClientProfile") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        if (caller.decoded?.recoveryOnly === true || caller.role !== "parent") {
          res.status(403).json({
            ok: false,
            error: "Прив'язка клієнтської картки доступна лише авторизованим клієнтам",
          });
          return;
        }

        const rawLogin = String(body.login || "").trim();
        const login = rawLogin.toLowerCase();
        const password = String(body.password || "").trim();
        if (!login || !password) {
          res.status(400).json({
            ok: false,
            error: "Введіть логін (або телефон) та пароль картки клієнта",
          });
          return;
        }

        const rateRef = await checkRateLimit(db, ip, `claim:${login}`);
        const usersCol = db.collection("users");
        let matchedDoc = null;

        const byLogin = await usersCol.where("loginId", "==", login).limit(5).get();
        matchedDoc = pickBestClientDoc(byLogin.docs);

        const digits = normalizePhoneDigits(rawLogin);
        if (!matchedDoc && digits.length >= 3) {
          const exactPhoneVariants = buildExactPhoneLookupVariants(rawLogin);
          if (exactPhoneVariants.length > 0) {
            const byExactPhone = await usersCol
              .where("phone", "in", exactPhoneVariants)
              .limit(5)
              .get();
            matchedDoc = pickBestClientDoc(byExactPhone.docs);
          }
        }

        if (!matchedDoc && digits.length >= 9) {
          const last9 = digits.slice(-9);
          const parentsSnap = await usersCol
            .where("role", "==", "parent")
            .get();
          const candidates = parentsSnap.docs.filter((d) => {
            const data = d.data() || {};
            if (d.id === caller.uid || data.mergedInto != null) return false;
            const pDigits = normalizePhoneDigits(data.phone);
            return pDigits.length >= 9 && pDigits.endsWith(last9);
          });
          if (candidates.length === 1) {
            matchedDoc = candidates[0];
          }
        }

        if (!matchedDoc || matchedDoc.id === caller.uid) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний логін або пароль картки клієнта",
          });
          return;
        }

        const targetData = matchedDoc.data() || {};
        const targetRoleLower = String(targetData.role || "parent").toLowerCase();
        if (targetRoleLower !== "parent" || targetData.mergedInto != null) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний логін або пароль картки клієнта",
          });
          return;
        }

        const secretState = await loadAndMigrateSecret(
          db,
          matchedDoc.id,
          targetData,
          null
        );
        if (
          !secretState.passwordHash ||
          !verifyPassword(password, secretState.passwordHash)
        ) {
          await recordAuthFailure(rateRef);
          res.status(401).json({
            ok: false,
            error: "Невірний логін або пароль картки клієнта",
          });
          return;
        }

        await clearAuthFailures(rateRef);
        const callerSnap = await usersCol.doc(caller.uid).get();
        const callerDocData = callerSnap.exists ? callerSnap.data() || {} : {};
        const callerEmail = String(
          caller.decoded.email || callerDocData.email || ""
        )
          .trim()
          .toLowerCase();
        const mergedData = {
          ...callerDocData,
          ...targetData,
          id: caller.uid,
          role: "parent",
          ...(callerEmail ? { email: callerEmail } : {}),
          ...(caller.decoded.picture && !targetData.avatarUrl
            ? { avatarUrl: caller.decoded.picture }
            : {}),
          onboardingCompleted: true,
          mergedFrom: matchedDoc.id,
          updatedAt: FieldValue.serverTimestamp(),
        };
        delete mergedData.password;
        delete mergedData.totpSecret;
        delete mergedData.mergedInto;

        await migrateLinkedClientDocuments(db, matchedDoc.id, caller.uid, mergedData);
        await usersCol.doc(caller.uid).set(
          {
            ...mergedData,
            password: FieldValue.delete(),
            totpSecret: FieldValue.delete(),
            mergedInto: FieldValue.delete(),
          },
          { merge: true }
        );
        if (needsPasswordRehash(secretState.passwordHash)) {
          await db.collection("user_secrets").doc(caller.uid).set(
            {
              userId: caller.uid,
              passwordHash: hashPassword(password),
              updatedAt: FieldValue.serverTimestamp(),
            },
            { merge: true }
          );
        }

        const claims = buildRoleClaims(caller.uid, mergedData, "parent");
        await adminAuth.setCustomUserClaims(caller.uid, claims);

        res.status(200).json({
          ok: true,
          claims,
          mergedFrom: matchedDoc.id,
          user: sanitizeUserPayload(caller.uid, mergedData),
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
        const authoritativeRole = String(
          existingTarget.role || caller.role || "parent"
        ).toLowerCase();
        const existingTargetBranch = String(existingTarget.branchId || "").trim();
        const isSelf = caller.uid === targetUserId;
        const isOwnerOrSuper =
          caller.role === "owner" || caller.role === "superAdmin";
        const isSelfPrivilegedManager =
          isSelf && (caller.role === "owner" || caller.role === "superAdmin");

        // Block any self-elevation via client-supplied targetRole / branchId / branchIds
        const effectiveTargetRole = targetSnap.exists
          ? authoritativeRole
          : isOwnerOrSuper && targetRole
            ? targetRole
            : caller.role === "admin" && targetRole === "coach"
              ? "coach"
              : "parent";
        const effectiveTargetBranch =
          isOwnerOrSuper || caller.role === "admin"
            ? targetBranchId || existingTargetBranch
            : existingTargetBranch;

        // Authorization checks
        const isAllowedBranchAdmin =
          caller.role === "admin" &&
          ["parent", "coach"].includes(effectiveTargetRole) &&
          (!existingTarget.role || ["parent", "coach"].includes(authoritativeRole)) &&
          callerManagesBranch(caller, existingTargetBranch || effectiveTargetBranch) &&
          (!targetBranchId || callerManagesBranch(caller, targetBranchId));

        if (!isOwnerOrSuper && !isAllowedBranchAdmin && !isSelf) {
          res.status(403).json({
            ok: false,
            error: "Недостатньо прав для зміни облікових даних цього користувача",
          });
          return;
        }

        // Only superAdmin may create or update owner/superAdmin credentials for other accounts
        if (
          !isSelfPrivilegedManager &&
          ["superadmin", "owner"].includes(effectiveTargetRole) &&
          caller.role !== "superAdmin"
        ) {
          res.status(403).json({
            ok: false,
            error: "Керування правами Owner / SuperAdmin доступне лише SuperAdmin",
          });
          return;
        }

        // Enforce password minimum length (8+ chars) for any new/updated password
        const hasRealPasswordUpdate =
          Boolean(newPassword) && newPassword !== "••••••";
        if (hasRealPasswordUpdate && newPassword.length < MIN_PASSWORD_LENGTH) {
          res.status(400).json({
            ok: false,
            error: `Пароль має містити щонайменше ${MIN_PASSWORD_LENGTH} символів`,
          });
          return;
        }

        const allowLoginChange = isOwnerOrSuper || isAllowedBranchAdmin;
        const effectiveNewLoginId = allowLoginChange ? newLoginId : null;

        if (!allowLoginChange && newLoginId) {
          const curLogin = String(existingTarget.loginId || "")
            .trim()
            .toLowerCase();
          if (curLogin !== newLoginId) {
            res.status(403).json({
              ok: false,
              error: "Зміна логіна доступна лише адміністратору",
            });
            return;
          }
        }

        if (effectiveNewLoginId) {
          const dupSnap = await db
            .collection("users")
            .where("loginId", "==", effectiveNewLoginId)
            .get();
          const conflict = dupSnap.docs.some((d) => d.id !== targetUserId);
          if (conflict) {
            res.status(409).json({
              ok: false,
              error: `Логін "${effectiveNewLoginId}" вже зайнятий іншим користувачем`,
            });
            return;
          }
        }

        const secretUpdates = {
          userId: targetUserId,
          updatedAt: FieldValue.serverTimestamp(),
        };
        if (hasRealPasswordUpdate) {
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
        if (effectiveNewLoginId) {
          userUpdates.loginId = effectiveNewLoginId;
        }
        batch.set(targetRef, userUpdates, { merge: true });

        if (effectiveTargetRole === "coach") {
          const coachUpdates = {
            password: FieldValue.delete(),
            totpSecret: FieldValue.delete(),
            loginId: FieldValue.delete(),
            phone: FieldValue.delete(),
            rateGroup: FieldValue.delete(),
            rateIndividual: FieldValue.delete(),
            rateSplit: FieldValue.delete(),
            updatedAt: FieldValue.serverTimestamp(),
          };
          batch.set(
            db.collection("coaches").doc(targetUserId),
            coachUpdates,
            { merge: true }
          );
        }

        await batch.commit();

        // Refresh custom claims strictly from server-verified authoritative data (NEVER raw client body on isSelf)
        try {
          await adminAuth.getUser(targetUserId);
          const mergedForClaims = {
            ...existingTarget,
            ...(isOwnerOrSuper && targetBranchId
              ? { branchId: targetBranchId }
              : {}),
            ...(isOwnerOrSuper && Array.isArray(body.branchIds)
              ? { branchIds: body.branchIds }
              : {}),
            role: existingTarget.role || effectiveTargetRole || "parent",
          };
          await adminAuth.setCustomUserClaims(
            targetUserId,
            buildRoleClaims(targetUserId, mergedForClaims, effectiveTargetRole)
          );
          if (hasRealPasswordUpdate) {
            await adminAuth.revokeRefreshTokens(targetUserId);
          }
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
              lastUsedTotpStep: 0,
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
          await adminAuth.revokeRefreshTokens(staffId).catch(() => {});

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

      if (action === "getOrCreateFamily") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const canonicalId =
          String(caller.decoded.appUserId || caller.uid || "").trim() ||
          caller.uid;
        const aliasId =
          typeof caller.userData?.aliasOf === "string"
            ? caller.userData.aliasOf.trim()
            : "";
        const lookupIds = Array.from(
          new Set([canonicalId, caller.uid, aliasId].filter(Boolean))
        );

        const existingSnap = await db
          .collection("families")
          .where("parentIds", "array-contains-any", lookupIds.slice(0, 10))
          .limit(3)
          .get();

        const fallbackName =
          String(
            caller.userData?.name || body.userName || caller.decoded.name || "Client"
          ).trim() || "Client";
        const fallbackPhone = String(
          caller.userData?.phone || body.userPhone || ""
        ).trim();
        const orgId =
          String(
            caller.userData?.organizationId || body.organizationId || "cityswim"
          ).trim() || "cityswim";
        const branchId =
          String(
            caller.branchId || caller.userData?.branchId || body.branchId || "kyiv"
          ).trim() || "kyiv";

        if (!existingSnap.empty) {
          // Prefer a paired family if multiple solitary drafts existed
          const chosenDoc =
            existingSnap.docs.find((d) => {
              const p = d.data()?.parentIds;
              return Array.isArray(p) && p.length > 1;
            }) || existingSnap.docs[0];
          const famData = { ...(chosenDoc.data() || {}) };
          const parentIds = Array.isArray(famData.parentIds)
            ? [...famData.parentIds.map((x) => String(x))]
            : [];
          let needsPatch = false;
          if (!parentIds.includes(canonicalId)) {
            parentIds.push(canonicalId);
            needsPatch = true;
          }
          const parentNames = { ...(famData.parentNames || {}) };
          const parentPhones = { ...(famData.parentPhones || {}) };
          if (!parentNames[canonicalId] && fallbackName) {
            parentNames[canonicalId] = fallbackName;
            needsPatch = true;
          }
          if (!parentPhones[canonicalId] && fallbackPhone) {
            parentPhones[canonicalId] = fallbackPhone;
            needsPatch = true;
          }
          let inviteCode = String(famData.inviteCode || "").trim();
          if (!inviteCode) {
            inviteCode = generateFamilyInviteCode();
            needsPatch = true;
          }

          for (const pId of parentIds) {
            if (!parentNames[pId]) {
              const pSnap = await db.collection("users").doc(pId).get();
              if (pSnap.exists) {
                const pData = pSnap.data() || {};
                if (pData.name) {
                  parentNames[pId] = String(pData.name).trim();
                  needsPatch = true;
                }
                if (pData.phone && !parentPhones[pId]) {
                  parentPhones[pId] = String(pData.phone).trim();
                  needsPatch = true;
                }
              }
            }
          }

          const updatedPayload = {
            ...famData,
            id: chosenDoc.id,
            primaryParentId: String(famData.primaryParentId || canonicalId),
            parentIds: parentIds.slice(0, 2),
            parentNames,
            parentPhones,
            inviteCode,
            organizationId: String(famData.organizationId || orgId),
            branchId: String(famData.branchId || branchId),
          };

          if (needsPatch) {
            await chosenDoc.ref.set(updatedPayload, { merge: true });
          }
          await db
            .collection("users")
            .doc(canonicalId)
            .set({ familyId: chosenDoc.id }, { merge: true });

          res.status(200).json({
            ok: true,
            family: serializeFamilyPayload(chosenDoc.id, updatedPayload),
          });
          return;
        }

        const deterministicId = `fam_${canonicalId}`;
        const docRef = db.collection("families").doc(deterministicId);
        const inviteCode = generateFamilyInviteCode();
        const nowTs = FieldValue.serverTimestamp();
        const parentNames = { [canonicalId]: fallbackName };
        const parentPhones = fallbackPhone ? { [canonicalId]: fallbackPhone } : {};

        const newFamilyDoc = {
          id: deterministicId,
          primaryParentId: canonicalId,
          parentIds: [canonicalId],
          parentNames,
          parentPhones,
          inviteCode,
          createdAt: nowTs,
          organizationId: orgId,
          branchId,
        };

        const batch = db.batch();
        batch.set(docRef, newFamilyDoc, { merge: true });
        batch.set(
          db.collection("users").doc(canonicalId),
          { familyId: deterministicId },
          { merge: true }
        );
        await batch.commit();

        res.status(200).json({
          ok: true,
          family: serializeFamilyPayload(deterministicId, {
            ...newFamilyDoc,
            createdAt: new Date().toISOString(),
          }),
        });
        return;
      }

      if (action === "joinFamilyByCode") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const canonicalId =
          String(caller.decoded.appUserId || caller.uid || "").trim() ||
          caller.uid;
        const cleanCode = normalizeFamilyInviteCode(body.inviteCode);
        if (!cleanCode) {
          res.status(400).json({
            ok: false,
            errorCode: "empty_code",
            error: "Введіть сімейний код",
          });
          return;
        }

        const famSnap = await db
          .collection("families")
          .where("inviteCode", "==", cleanCode)
          .limit(1)
          .get();
        if (famSnap.empty) {
          res.status(404).json({
            ok: false,
            errorCode: "code_not_found",
            error: "Код не знайдено",
          });
          return;
        }

        const targetDoc = famSnap.docs[0];
        const famData = targetDoc.data() || {};
        const existingParentIds = Array.isArray(famData.parentIds)
          ? famData.parentIds.map((x) => String(x))
          : [];

        if (
          existingParentIds.includes(canonicalId) ||
          existingParentIds.includes(caller.uid)
        ) {
          res.status(409).json({
            ok: false,
            errorCode: "already_in_this_family",
            error: "Ви вже приєднані до цієї сім'ї",
          });
          return;
        }
        if (existingParentIds.length >= 2) {
          res.status(409).json({
            ok: false,
            errorCode: "already_2_parents",
            error: "У цій сім'ї вже об'єднано два акаунти батьків",
          });
          return;
        }

        const myExistingSnap = await db
          .collection("families")
          .where("parentIds", "array-contains", canonicalId)
          .get();

        const batch = db.batch();
        for (const myDoc of myExistingSnap.docs) {
          if (myDoc.id === targetDoc.id) continue;
          const myPIds = Array.isArray(myDoc.data()?.parentIds)
            ? myDoc.data().parentIds
            : [];
          if (myPIds.length > 1) {
            res.status(409).json({
              ok: false,
              errorCode: "already_in_another_family",
              error: "Ваш акаунт вже об'єднаний з іншою сім'єю",
            });
            return;
          }
          batch.delete(myDoc.ref);
        }

        const updatedParentIds = Array.from(
          new Set([...existingParentIds, canonicalId])
        );
        const updatedNames = { ...(famData.parentNames || {}) };
        const updatedPhones = { ...(famData.parentPhones || {}) };

        const myName =
          String(
            caller.userData?.name || body.userName || caller.decoded.name || "Partner"
          ).trim() || "Partner";
        const myPhone = String(
          caller.userData?.phone || body.userPhone || ""
        ).trim();
        updatedNames[canonicalId] = myName;
        if (myPhone) updatedPhones[canonicalId] = myPhone;

        for (const pId of updatedParentIds) {
          const uSnap = await db.collection("users").doc(pId).get();
          if (uSnap.exists) {
            const uData = uSnap.data() || {};
            if (!updatedNames[pId] && uData.name) {
              updatedNames[pId] = String(uData.name).trim();
            }
            if (!updatedPhones[pId] && uData.phone) {
              updatedPhones[pId] = String(uData.phone).trim();
            }
          }
          batch.set(
            db.collection("users").doc(pId),
            { familyId: targetDoc.id },
            { merge: true }
          );
        }

        batch.update(targetDoc.ref, {
          parentIds: updatedParentIds,
          parentNames: updatedNames,
          parentPhones: updatedPhones,
        });

        const childrenSnap = await db
          .collection("children")
          .where("parentId", "in", updatedParentIds.slice(0, 10))
          .get();
        for (const childDoc of childrenSnap.docs) {
          batch.update(childDoc.ref, {
            parentIds: updatedParentIds,
            familyId: targetDoc.id,
          });
        }

        await batch.commit();

        res.status(200).json({
          ok: true,
          family: serializeFamilyPayload(targetDoc.id, {
            ...famData,
            parentIds: updatedParentIds,
            parentNames: updatedNames,
            parentPhones: updatedPhones,
          }),
        });
        return;
      }

      if (action === "leaveFamily") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const canonicalId =
          String(caller.decoded.appUserId || caller.uid || "").trim() ||
          caller.uid;
        const requestedTarget = String(body.targetParentId || "").trim();
        const idToRemove = requestedTarget || canonicalId;

        const famSnap = await db
          .collection("families")
          .where("parentIds", "array-contains-any", [canonicalId, caller.uid])
          .limit(1)
          .get();
        if (famSnap.empty) {
          res.status(200).json({ ok: true });
          return;
        }

        const famDoc = famSnap.docs[0];
        const famData = famDoc.data() || {};
        const oldParentIds = Array.isArray(famData.parentIds)
          ? famData.parentIds.map((x) => String(x))
          : [];
        if (!oldParentIds.includes(idToRemove)) {
          res.status(403).json({
            ok: false,
            error: "Користувач не входить до цієї сім'ї",
          });
          return;
        }

        const updatedParentIds = oldParentIds.filter((id) => id !== idToRemove);
        const updatedNames = { ...(famData.parentNames || {}) };
        const updatedPhones = { ...(famData.parentPhones || {}) };
        delete updatedNames[idToRemove];
        delete updatedPhones[idToRemove];

        const batch = db.batch();
        if (updatedParentIds.length === 0) {
          batch.delete(famDoc.ref);
        } else {
          batch.update(famDoc.ref, {
            primaryParentId: updatedParentIds[0],
            parentIds: updatedParentIds,
            parentNames: updatedNames,
            parentPhones: updatedPhones,
          });
        }

        batch.set(
          db.collection("users").doc(idToRemove),
          { familyId: FieldValue.delete() },
          { merge: true }
        );

        const childrenByFamily = await db
          .collection("children")
          .where("familyId", "==", famDoc.id)
          .get();
        for (const childDoc of childrenByFamily.docs) {
          const cData = childDoc.data() || {};
          const isOwnedByRemoved = cData.parentId === idToRemove;
          const nextChildParents = isOwnedByRemoved
            ? [idToRemove]
            : (Array.isArray(cData.parentIds) ? cData.parentIds : []).filter(
                (id) => id !== idToRemove
              );
          const childUpdates = {
            parentIds:
              nextChildParents.length > 0
                ? nextChildParents
                : cData.parentId
                  ? [cData.parentId]
                  : [],
          };
          if (updatedParentIds.length === 0 || isOwnedByRemoved) {
            childUpdates.familyId = FieldValue.delete();
          }
          batch.update(childDoc.ref, childUpdates);
        }

        await batch.commit();
        res.status(200).json({ ok: true });
        return;
      }

      if (action === "graduateChildToAdult") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const childId = String(body.childId || "").trim();
        const cleanPhone = String(body.cleanPhone || "").trim();
        const suppliedPassword = String(body.password || "").trim();
        if (suppliedPassword && suppliedPassword.length < MIN_PASSWORD_LENGTH) {
          res.status(400).json({
            ok: false,
            error: `Пароль має містити щонайменше ${MIN_PASSWORD_LENGTH} символів`,
          });
          return;
        }
        const rawPassword =
          suppliedPassword || generateSecureTemporaryPassword(10);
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
          ...(suppliedPassword ? {} : { temporaryPassword: rawPassword }),
        });
        return;
      }

      if (action === "saveChild") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const canonicalId =
          String(caller.decoded.appUserId || caller.uid || "").trim() ||
          caller.uid;
        const aliasId = String(caller.userData?.aliasOf || "").trim();
        const callerIds = Array.from(
          new Set([caller.uid, canonicalId, aliasId].filter(Boolean))
        );

        const childName = String(body.name || "").trim();
        if (!childName || childName.length > 120) {
          res.status(400).json({
            ok: false,
            error: "Введіть коректне ім'я дитини",
          });
          return;
        }

        const birthDateRaw =
          body.birthDate != null ? String(body.birthDate).trim() : "";
        const birthDateIso =
          birthDateRaw && !Number.isNaN(Date.parse(birthDateRaw))
            ? birthDateRaw
            : null;
        const calculatedAge = birthDateIso
          ? calculateChildAgeFromBirthDate(birthDateIso)
          : body.age != null
            ? Number(body.age)
            : null;

        if (
          calculatedAge != null &&
          (!Number.isFinite(calculatedAge) ||
            calculatedAge < 0 ||
            calculatedAge > 15)
        ) {
          res.status(400).json({
            ok: false,
            error: "Вік дитини має бути до 15 років включно",
          });
          return;
        }

        const colorHex = String(body.colorHex || "").trim() || null;
        const notes =
          typeof body.notes === "string" ? body.notes.trim() : null;
        const goal =
          typeof body.goal === "string" ? body.goal.trim() : null;
        const isUpdate = body.isUpdate === true;
        const requestedChildId = String(body.childId || "").trim();

        let famDoc = null;
        if (callerIds.length > 0) {
          const famSnap = await db
            .collection("families")
            .where("parentIds", "array-contains-any", callerIds.slice(0, 10))
            .limit(3)
            .get();
          if (!famSnap.empty) {
            famDoc =
              famSnap.docs.find(
                (d) =>
                  Array.isArray(d.data()?.parentIds) &&
                  d.data().parentIds.length > 1
              ) || famSnap.docs[0];
          }
        }
        const famData = famDoc ? famDoc.data() || {} : null;
        const famParentIds =
          famData && Array.isArray(famData.parentIds)
            ? famData.parentIds.map((x) => String(x)).filter(Boolean)
            : [];

        if (isUpdate || requestedChildId) {
          const existingRef = db.collection("children").doc(requestedChildId);
          const existingSnap = requestedChildId
            ? await existingRef.get()
            : { exists: false };

          if (isUpdate && !existingSnap.exists) {
            res.status(404).json({
              ok: false,
              error: "Профіль дитини не знайдено",
            });
            return;
          }

          if (existingSnap.exists) {
            const existingData = existingSnap.data() || {};
            const existingParentIds = Array.isArray(existingData.parentIds)
              ? existingData.parentIds.map((x) => String(x))
              : [];
            const isStaffAllowed =
              caller.role === "owner" ||
              caller.role === "superAdmin" ||
              (caller.role === "admin" &&
                callerManagesBranch(
                  caller,
                  String(existingData.branchId || "")
                ));
            const isParentOwner =
              callerIds.includes(String(existingData.parentId || "")) ||
              existingParentIds.some((id) => callerIds.includes(id)) ||
              (Boolean(existingData.familyId) &&
                Boolean(famDoc) &&
                existingData.familyId === famDoc.id);

            if (!isStaffAllowed && !isParentOwner) {
              res.status(403).json({
                ok: false,
                error: "Недостатньо прав для редагування профілю дитини",
              });
              return;
            }

            const nextParentIds = isStaffAllowed
              ? existingParentIds
              : Array.from(
                  new Set(
                    [
                      ...existingParentIds,
                      ...famParentIds,
                      String(existingData.parentId || ""),
                      canonicalId,
                    ].filter(Boolean)
                  )
                ).slice(0, 2);

            const updates = {
              name: childName,
              age: calculatedAge,
              birthDate: birthDateIso,
              ...(colorHex ? { colorHex } : {}),
              ...(nextParentIds.length > 0 ? { parentIds: nextParentIds } : {}),
              ...(famDoc && !existingData.familyId
                ? { familyId: famDoc.id }
                : {}),
            };

            await existingRef.update(updates);
            res.status(200).json({
              ok: true,
              child: {
                ...existingData,
                id: existingRef.id,
                ...updates,
              },
            });
            return;
          }
        }

        let canonicalUserData = caller.userData || {};
        if (canonicalId !== caller.uid) {
          const cSnap = await db.collection("users").doc(canonicalId).get();
          if (cSnap.exists) {
            canonicalUserData = cSnap.data() || canonicalUserData;
          }
        }

        const effectiveBranchId =
          String(
            canonicalUserData.branchId ||
              body.branchId ||
              caller.branchId ||
              "kyiv"
          ).trim() || "kyiv";
        const effectiveOrgId =
          String(
            canonicalUserData.organizationId ||
              body.organizationId ||
              "cityswim"
          ).trim() || "cityswim";

        const childRef = requestedChildId
          ? db.collection("children").doc(requestedChildId)
          : db.collection("children").doc();
        const mergedParents = Array.from(
          new Set([...famParentIds, canonicalId, caller.uid].filter(Boolean))
        ).slice(0, 2);
        if (!mergedParents.includes(canonicalId)) {
          mergedParents[0] = canonicalId;
        }

        const newChildPayload = {
          id: childRef.id,
          parentId: canonicalId,
          parentIds: mergedParents,
          ...(famDoc ? { familyId: famDoc.id } : {}),
          name: childName,
          age: calculatedAge,
          birthDate: birthDateIso,
          colorHex: colorHex || "0xFF40C4FF",
          ...(notes != null ? { notes } : {}),
          ...(goal ? { goal } : {}),
          organizationId: effectiveOrgId,
          branchId: effectiveBranchId,
        };

        await childRef.set(newChildPayload);
        res.status(200).json({ ok: true, child: newChildPayload });
        return;
      }

      if (action === "deleteChild") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        const canonicalId =
          String(caller.decoded.appUserId || caller.uid || "").trim() ||
          caller.uid;
        const aliasId = String(caller.userData?.aliasOf || "").trim();
        const callerIds = Array.from(
          new Set([caller.uid, canonicalId, aliasId].filter(Boolean))
        );
        const childId = String(body.childId || "").trim();
        if (!childId) {
          res.status(400).json({
            ok: false,
            error: "Не вказано ідентифікатор дитини",
          });
          return;
        }

        const childRef = db.collection("children").doc(childId);
        const childSnap = await childRef.get();
        if (!childSnap.exists) {
          res.status(200).json({ ok: true, alreadyDeleted: true });
          return;
        }

        const childData = childSnap.data() || {};
        const childParentIds = Array.isArray(childData.parentIds)
          ? childData.parentIds.map((x) => String(x))
          : [];

        let famDoc = null;
        if (callerIds.length > 0) {
          const famSnap = await db
            .collection("families")
            .where("parentIds", "array-contains-any", callerIds.slice(0, 10))
            .limit(3)
            .get();
          if (!famSnap.empty) {
            famDoc =
              famSnap.docs.find(
                (d) =>
                  Array.isArray(d.data()?.parentIds) &&
                  d.data().parentIds.length > 1
              ) || famSnap.docs[0];
          }
        }

        const isStaffAllowed =
          caller.role === "owner" ||
          caller.role === "superAdmin" ||
          (caller.role === "admin" &&
            callerManagesBranch(caller, String(childData.branchId || "")));
        const isParentOwner =
          callerIds.includes(String(childData.parentId || "")) ||
          childParentIds.some((id) => callerIds.includes(id)) ||
          (Boolean(childData.familyId) &&
            Boolean(famDoc) &&
            childData.familyId === famDoc.id);

        if (!isStaffAllowed && !isParentOwner) {
          res.status(403).json({
            ok: false,
            error: "Недостатньо прав для видалення профілю дитини",
          });
          return;
        }

        const classesSnap = await db
          .collection("classes")
          .where("enrolledChildIds", "array-contains", childId)
          .get();

        const classRefsById = {};
        const cleanupInputs = [];
        for (const clsDoc of classesSnap.docs) {
          const clsData = clsDoc.data() || {};
          classRefsById[clsDoc.id] = clsDoc.ref;
          cleanupInputs.push({
            classId: clsDoc.id,
            title: String(clsData.title || ""),
            startTime: clsData.startTime || null,
            enrolledChildIds: Array.isArray(clsData.enrolledChildIds)
              ? clsData.enrolledChildIds
              : [],
            attendedChildIds: Array.isArray(clsData.attendedChildIds)
              ? clsData.attendedChildIds
              : [],
            bookedSubscriptions:
              clsData.bookedSubscriptions &&
              typeof clsData.bookedSubscriptions === "object"
                ? clsData.bookedSubscriptions
                : {},
            isCustomBooking: clsData.isCustomBooking === true,
            createdByRole: clsData.createdByRole || null,
          });
        }

        const nowDate = new Date();
        const cleanupPlan = evaluateChildDeletionCleanup(
          childId,
          cleanupInputs,
          nowDate
        );

        const batch = db.batch();
        for (const mutation of cleanupPlan.classMutations) {
          const clsRef = classRefsById[mutation.classId];
          if (!clsRef) continue;
          if (mutation.deleteClass) {
            batch.delete(clsRef);
          } else {
            batch.update(clsRef, {
              enrolledChildIds: mutation.updatedEnrolledChildIds,
              attendedChildIds: mutation.updatedAttendedChildIds,
              bookedSubscriptions: mutation.updatedBookedSubscriptions,
            });
          }
        }

        let refundedPasses = 0;
        for (const [subId, refundCount] of Object.entries(
          cleanupPlan.refundsBySubId
        )) {
          const subRef = db.collection("subscriptions").doc(subId);
          const subSnap = await subRef.get();
          if (subSnap.exists && subSnap.data()) {
            const subData = subSnap.data() || {};
            const cur = Number(subData.remainingClasses || 0);
            const total = Number(subData.totalClasses || 0);
            const nextRemaining =
              total > 0
                ? Math.min(total, Math.max(0, cur + Number(refundCount)))
                : cur + Number(refundCount);

            let expiryMs = null;
            if (
              subData.expiryDate &&
              typeof subData.expiryDate.toDate === "function"
            ) {
              expiryMs = subData.expiryDate.toDate().getTime();
            } else if (
              typeof subData.expiryDate === "string" &&
              subData.expiryDate.trim()
            ) {
              const parsed = Date.parse(subData.expiryDate);
              if (!Number.isNaN(parsed)) expiryMs = parsed;
            }
            const notExpired = expiryMs == null || expiryMs > nowDate.getTime();
            batch.update(subRef, {
              remainingClasses: nextRemaining,
              ...(notExpired && nextRemaining > 0 ? { isActive: true } : {}),
            });
            refundedPasses += Math.max(0, nextRemaining - cur);
          }
        }

        batch.delete(childRef);
        await batch.commit();

        res.status(200).json({
          ok: true,
          refundedPasses,
        });
        return;
      }

      if (action === "deleteOwnAccount") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        if (["owner", "superAdmin", "admin", "coach"].includes(caller.role)) {
          res.status(403).json({
            ok: false,
            error: "Службові акаунти персоналу видаляються лише власником школи",
          });
          return;
        }

        const canonicalId =
          String(caller.decoded.appUserId || caller.uid || "").trim() ||
          caller.uid;
        const aliasId = String(caller.userData?.aliasOf || "").trim();
        const callerIds = Array.from(
          new Set([caller.uid, canonicalId, aliasId].filter(Boolean))
        );
        const nowDate = new Date();
        const batch = db.batch();

        // 1. Resolve family membership: preserve partner & shared children if paired
        let remainingPartnerIds = [];
        if (callerIds.length > 0) {
          const famSnap = await db
            .collection("families")
            .where("parentIds", "array-contains-any", callerIds.slice(0, 10))
            .get();
          for (const famDoc of famSnap.docs) {
            const famData = famDoc.data() || {};
            const pIds = Array.isArray(famData.parentIds)
              ? famData.parentIds.map((x) => String(x)).filter(Boolean)
              : [];
            const survivors = pIds.filter((id) => !callerIds.includes(id));
            if (survivors.length === 0) {
              batch.delete(famDoc.ref);
            } else {
              remainingPartnerIds = Array.from(
                new Set([...remainingPartnerIds, ...survivors])
              );
              const nextNames = { ...(famData.parentNames || {}) };
              const nextPhones = { ...(famData.parentPhones || {}) };
              for (const cid of callerIds) {
                delete nextNames[cid];
                delete nextPhones[cid];
              }
              batch.update(famDoc.ref, {
                primaryParentId: callerIds.includes(
                  String(famData.primaryParentId || "")
                )
                  ? survivors[0]
                  : famData.primaryParentId,
                parentIds: survivors,
                parentNames: nextNames,
                parentPhones: nextPhones,
              });
            }
          }
        }

        // 2. Resolve children: transfer to surviving partner if paired, else delete solo children
        const childDocsMap = new Map();
        for (const cid of callerIds) {
          const byParent = await db
            .collection("children")
            .where("parentId", "==", cid)
            .get();
          for (const d of byParent.docs) childDocsMap.set(d.id, d);
          const byParents = await db
            .collection("children")
            .where("parentIds", "array-contains", cid)
            .get();
          for (const d of byParents.docs) childDocsMap.set(d.id, d);
        }

        const participantIdsToUnenroll = new Set(callerIds);
        for (const [childId, childDoc] of childDocsMap.entries()) {
          const cData = childDoc.data() || {};
          const existingParents = Array.isArray(cData.parentIds)
            ? cData.parentIds.map((x) => String(x)).filter(Boolean)
            : [];
          const childSurvivors = Array.from(
            new Set([
              ...existingParents.filter((id) => !callerIds.includes(id)),
              ...remainingPartnerIds,
            ])
          );
          if (childSurvivors.length > 0) {
            batch.update(childDoc.ref, {
              parentId: callerIds.includes(String(cData.parentId || ""))
                ? childSurvivors[0]
                : cData.parentId,
              parentIds: childSurvivors.slice(0, 2),
            });
          } else {
            participantIdsToUnenroll.add(childId);
            batch.delete(childDoc.ref);
          }
        }

        // 3. Unenroll ONLY from future unattended classes (preserve all historical attendance for payroll!)
        const touchedClassDocs = new Map();
        for (const pid of participantIdsToUnenroll) {
          const clsSnap = await db
            .collection("classes")
            .where("enrolledChildIds", "array-contains", pid)
            .get();
          for (const clsDoc of clsSnap.docs) {
            if (!touchedClassDocs.has(clsDoc.id)) {
              touchedClassDocs.set(clsDoc.id, {
                ref: clsDoc.ref,
                data: { ...(clsDoc.data() || {}) },
              });
            }
          }
        }

        for (const [clsId, entry] of touchedClassDocs.entries()) {
          let currentData = entry.data;
          let shouldDelete = false;
          let mutated = false;
          for (const pid of participantIdsToUnenroll) {
            const evalRes = evaluateChildDeletionCleanup({
              childId: pid,
              nowMs: nowDate.getTime(),
              classes: [{ classId: clsId, ...currentData }],
            });
            if (evalRes.classMutations.length > 0) {
              const mut = evalRes.classMutations[0];
              mutated = true;
              if (mut.deleteClass) {
                shouldDelete = true;
                break;
              }
              currentData = {
                ...currentData,
                enrolledChildIds: mut.updatedEnrolledChildIds,
                bookedSubscriptions: mut.updatedBookedSubscriptions,
              };
            }
          }
          if (shouldDelete) {
            batch.delete(entry.ref);
          } else if (mutated) {
            batch.update(entry.ref, {
              enrolledChildIds: currentData.enrolledChildIds || [],
              bookedSubscriptions: currentData.bookedSubscriptions || {},
              updatedAt: FieldValue.serverTimestamp(),
            });
          }
        }

        // 4. Deactivate/delete subscriptions (unless shared with surviving family partner)
        for (const cid of callerIds) {
          const subsSnap = await db
            .collection("subscriptions")
            .where("userId", "==", cid)
            .get();
          for (const subDoc of subsSnap.docs) {
            if (remainingPartnerIds.length > 0) {
              batch.update(subDoc.ref, {
                userId: remainingPartnerIds[0],
                user_id: remainingPartnerIds[0],
              });
            } else {
              batch.delete(subDoc.ref);
            }
          }
        }

        // 5. Delete /user_secrets and /users records for caller
        for (const cid of callerIds) {
          batch.delete(db.collection("user_secrets").doc(cid));
          batch.delete(db.collection("users").doc(cid));
        }

        await batch.commit();

        // 6. Delete Firebase Auth account(s)
        for (const authId of new Set([caller.uid, canonicalId])) {
          if (authId) {
            await adminAuth.deleteUser(authId).catch(() => {});
          }
        }

        res.status(200).json({
          ok: true,
          deletedUserId: canonicalId,
        });
        return;
      }

      if (action === "issueRecoveryGuestToken") {
        // Rate-limit token minting per IP (max 20 tokens per 10 min window)
        const bucketHash = crypto
          .createHash("sha256")
          .update(`${ip}:recovery_guest_token`, "utf8")
          .digest("hex")
          .slice(0, 40);
        const rateRef = db.collection("auth_rate_limits").doc(bucketHash);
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
          const count = Number(data.failures || 0);
          if (now - windowStart >= RATE_LIMIT_WINDOW_MS) {
            tx.set(rateRef, {
              failures: 1,
              windowStartMs: now,
              updatedAt: FieldValue.serverTimestamp(),
            });
            return;
          }
          if (count >= 20) {
            const err = new Error(
              "Забагато спроб відновлення доступу. Зачекайте кілька хвилин і спробуйте знову."
            );
            err.statusCode = 429;
            throw err;
          }
          tx.update(rateRef, {
            failures: count + 1,
            updatedAt: FieldValue.serverTimestamp(),
          });
        });

        const existingGuestUid = String(body.existingGuestUid || "").trim();
        const isValidExisting = /^rec_[a-f0-9]{16,32}$/.test(existingGuestUid);
        const guestUid = isValidExisting
          ? existingGuestUid
          : `rec_${crypto.randomBytes(12).toString("hex")}`;

        const customToken = await adminAuth.createCustomToken(guestUid, {
          role: "recovery_guest",
          recoveryOnly: true,
        });

        res.status(200).json({
          ok: true,
          customToken,
          guestUid,
          dialogId: `recovery_${guestUid}`,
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

      if (action === "switchClientBranch") {
        const caller = await verifyBearerCaller(req, db, adminAuth);
        if (caller.decoded?.recoveryOnly === true || caller.role !== "parent") {
          res.status(403).json({
            ok: false,
            error: "Перемикання філії клієнта доступне лише клієнтам",
          });
          return;
        }
        const newBranchId = String(body.branchId || "").trim().toLowerCase();
        if (!newBranchId || newBranchId.length > 48) {
          res.status(400).json({ ok: false, error: "Некоректний ідентифікатор філії" });
          return;
        }
        if (!["kyiv", "vienna"].includes(newBranchId)) {
          const branchSnap = await db.collection("branches").doc(newBranchId).get();
          if (!branchSnap.exists) {
            res.status(404).json({ ok: false, error: "Філію не знайдено" });
            return;
          }
        }

        const existingBranchIds = Array.isArray(caller.userData?.branchIds)
          ? caller.userData.branchIds.map((b) => String(b || "").trim()).filter(Boolean)
          : [];
        const nextBranchIds = Array.from(new Set([...existingBranchIds, newBranchId]));

        const batch = db.batch();
        batch.set(
          db.collection("users").doc(caller.uid),
          {
            branchId: newBranchId,
            branchIds: nextBranchIds,
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
        const childrenSnap = await db
          .collection("children")
          .where("parentId", "==", caller.uid)
          .get();
        for (const cDoc of childrenSnap.docs) {
          batch.update(cDoc.ref, { branchId: newBranchId });
        }
        await batch.commit();

        const claims = buildRoleClaims(
          caller.uid,
          { ...caller.userData, branchId: newBranchId, branchIds: nextBranchIds },
          "parent"
        );
        await adminAuth.setCustomUserClaims(caller.uid, claims);

        res.status(200).json({
          ok: true,
          branchId: newBranchId,
          branchIds: nextBranchIds,
          claims,
        });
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
    sanitizeUserPayload,
    generateFamilyInviteCode,
    normalizeFamilyInviteCode,
    isSyntheticLegacyShadowUser,
    pickBestClientDoc,
    buildExactPhoneLookupVariants,
    calculateChildAgeFromBirthDate,
    evaluateChildDeletionCleanup,
    resolveOnboardingProfileFields,
    normalizeOnboardingChildrenInput,
  },
};
