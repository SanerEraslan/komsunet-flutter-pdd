import { setGlobalOptions } from "firebase-functions/v2/options";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { initializeApp } from "firebase-admin/app";
import {
  DocumentData,
  FieldValue,
  getFirestore,
  Timestamp,
  Transaction,
} from "firebase-admin/firestore";

initializeApp();
const db = getFirestore();

// Firestore veritabanınızın kurulu olduğu bölgeyle eşleştirin (örn. europe-west1 / europe-west3)
setGlobalOptions({ region: "europe-west1", maxInstances: 10 });

// =============================================================================
// ORTAK YARDIMCILAR
// =============================================================================

function isNonEmptyString(val: unknown): val is string {
  return typeof val === "string" && val.trim().length > 0;
}

function isSiteAccessibleData(siteData: DocumentData | undefined): boolean {
  if (!siteData || siteData.isActive !== true) return false;
  const expiresAt = siteData.subscriptionExpiresAt;
  if (expiresAt === null || expiresAt === undefined) return true;
  if (expiresAt instanceof Timestamp) {
    return Timestamp.now().toMillis() <= expiresAt.toMillis();
  }
  return false;
}

async function requireSiteAdmin(
  tx: Transaction,
  uid: string,
  siteId: string
): Promise<DocumentData> {
  const userRef = db.collection("users").doc(uid);
  const siteRef = db.collection("sites").doc(siteId);
  const [userSnap, siteSnap] = await Promise.all([tx.get(userRef), tx.get(siteRef)]);

  if (!userSnap.exists) {
    throw new HttpsError("permission-denied", "Kullanıcı kaydı bulunamadı.");
  }
  const userData = userSnap.data()!;
  if (
    userData.isActive !== true ||
    userData.isApproved !== true ||
    userData.roleId !== "admin" ||
    userData.siteId !== siteId
  ) {
    throw new HttpsError("permission-denied", "Bu site için yönetici yetkiniz yok.");
  }
  if (!siteSnap.exists || !isSiteAccessibleData(siteSnap.data())) {
    throw new HttpsError("failed-precondition", "Site pasif veya abonelik süresi dolmuş.");
  }
  return siteSnap.data()!;
}

async function createAdminNotificationOnce(params: {
  notifId: string;
  siteId: string;
  title: string;
  body: string;
  type: string;
  extra?: Record<string, unknown>;
}): Promise<void> {
  const ref = db.collection("notifications").doc(params.notifId);
  try {
    await ref.create({
      siteId: params.siteId,
      userId: null,
      targetRole: "admin",
      title: params.title,
      body: params.body,
      type: params.type,
      isRead: false,
      readBy: [],
      createdAt: FieldValue.serverTimestamp(),
      ...(params.extra ?? {}),
    });
  } catch (err: unknown) {
    const code = (err as { code?: number | string })?.code;
    if (code === 6 || code === "already-exists") return;
    throw err;
  }
}

// =============================================================================
// 1. BİLDİRİM TETİKLEYİCİLERİ
// =============================================================================

export const onUserPendingNotifyAdmin = onDocumentCreated(
  "users/{userId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const data = snap.data();

    if (data.isApproved !== false || !isNonEmptyString(data.siteId)) return;
    const fullName = isNonEmptyString(data.fullName) ? data.fullName.trim() : "Yeni kullanıcı";

    await createAdminNotificationOnce({
      notifId: `user_pending_${event.params.userId}`,
      siteId: data.siteId,
      title: "Yeni Üyelik Onayı",
      body: `${fullName} hesabını oluşturdu ve onay bekliyor.`,
      type: "user_pending",
    });
  }
);

export const onPaymentCreatedNotifyAdmin = onDocumentCreated(
  "payments/{paymentId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const data = snap.data();

    if (data.status !== "pending" || !isNonEmptyString(data.siteId)) return;
    const amount = typeof data.amount === "number" ? data.amount.toFixed(2) : "";

    await createAdminNotificationOnce({
      notifId: `payment_pending_${event.params.paymentId}`,
      siteId: data.siteId,
      title: "Yeni Ödeme Bildirimi",
      body: amount
        ? `${amount} TL tutarında onay bekleyen bir ödeme bildirimi var.`
        : "Onay bekleyen yeni bir ödeme bildirimi var.",
      type: "payment_pending",
    });
  }
);

export const onMaintenanceCreatedNotifyAdmin = onDocumentCreated(
  "maintenance_requests/{requestId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const data = snap.data();

    if (data.status !== "open" || !isNonEmptyString(data.siteId)) return;
    const rawTitle = isNonEmptyString(data.title) ? data.title.trim() : "Yeni arıza kaydı";
    const title = rawTitle.length > 80 ? `${rawTitle.slice(0, 80)}…` : rawTitle;

    await createAdminNotificationOnce({
      notifId: `maintenance_open_${event.params.requestId}`,
      siteId: data.siteId,
      title: "Yeni Arıza Talebi",
      body: title,
      type: "maintenance_created",
    });
  }
);

// =============================================================================
// 2. ANKET OY SAYACI (IDEMPOTENT TRANSACTION)
// =============================================================================

export const onPollVoteCreated = onDocumentCreated(
  "poll_votes/{voteId}",
  async (event) => {
    const voteSnap = event.data;
    if (!voteSnap) return;
    const voteRef = voteSnap.ref;

    await db.runTransaction(async (tx) => {
      const freshVote = await tx.get(voteRef);
      if (!freshVote.exists) return;
      const voteData = freshVote.data()!;

      if (voteData.counted === true) return;
      if (
        !isNonEmptyString(voteData.pollId) ||
        !isNonEmptyString(voteData.optionId) ||
        !isNonEmptyString(voteData.siteId)
      ) {
        return;
      }

      const pollRef = db.collection("polls").doc(voteData.pollId);
      const pollSnap = await tx.get(pollRef);
      if (!pollSnap.exists) return;

      const pollData = pollSnap.data()!;
      if (pollData.siteId !== voteData.siteId) return;

      const optionId = voteData.optionId;
      if (optionId.length > 128 || ["__proto__", "constructor", "prototype"].includes(optionId)) {
        return;
      }

      if (Array.isArray(pollData.options)) {
        const isValidOption = pollData.options.some(
          (opt: unknown) =>
            opt !== null &&
            typeof opt === "object" &&
            (opt as { id?: unknown }).id === optionId
        );
        if (!isValidOption) return;
      }

      const rawCounts =
        pollData.optionCounts && typeof pollData.optionCounts === "object"
          ? (pollData.optionCounts as Record<string, unknown>)
          : {};
      const currentOptionCount =
        Object.prototype.hasOwnProperty.call(rawCounts, optionId) &&
        typeof rawCounts[optionId] === "number"
          ? (rawCounts[optionId] as number)
          : 0;
      const currentTotal =
        typeof pollData.totalVotes === "number" ? pollData.totalVotes : 0;

      tx.update(pollRef, {
        optionCounts: {
          ...rawCounts,
          [optionId]: currentOptionCount + 1,
        },
        totalVotes: currentTotal + 1,
      });
      tx.update(voteRef, {
        counted: true,
        countedAt: FieldValue.serverTimestamp(),
      });
    });
  }
);

// =============================================================================
// 3. ATOMİK DAİRE EKLEME / SİLME
// =============================================================================

export const createApartmentAtomic = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Oturum açmanız gerekiyor.");
  }

  const input = (request.data ?? {}) as {
    siteId?: unknown;
    blockId?: unknown;
    apartmentData?: Record<string, unknown>;
  };
  if (!isNonEmptyString(input.siteId) || !isNonEmptyString(input.blockId)) {
    throw new HttpsError("invalid-argument", "siteId ve blockId zorunludur.");
  }
  const siteId = input.siteId;
  const blockId = input.blockId;

  const rawApt = input.apartmentData ?? {};
  const allowedAptPayload: Record<string, unknown> = {
    siteId,
    blockId,
    licensePlates: Array.isArray(rawApt.licensePlates)
      ? rawApt.licensePlates.slice(0, 20)
      : [],
    createdAt: FieldValue.serverTimestamp(),
  };
  for (const key of ["number", "floor", "type", "ownerId", "tenantId"]) {
    if (key in rawApt) allowedAptPayload[key] = rawApt[key];
  }

  const newAptRef = db.collection("apartments").doc();

  await db.runTransaction(async (tx) => {
    const siteData = await requireSiteAdmin(tx, request.auth!.uid, siteId);
    const blockRef = db.collection("blocks").doc(blockId);
    const blockSnap = await tx.get(blockRef);

    if (!blockSnap.exists || blockSnap.data()?.siteId !== siteId) {
      throw new HttpsError("not-found", "Blok bu siteye ait değil veya bulunamadı.");
    }

    const currentSiteCount =
      typeof siteData.apartmentCount === "number" ? siteData.apartmentCount : 0;
    const maxApartments =
      typeof siteData.maxApartments === "number" ? siteData.maxApartments : 100;
    if (currentSiteCount >= maxApartments) {
      throw new HttpsError("resource-exhausted", "Site daire kotası dolmuştur.");
    }

    const currentBlockCount =
      typeof blockSnap.data()?.apartmentCount === "number"
        ? (blockSnap.data()!.apartmentCount as number)
        : 0;

    tx.set(newAptRef, allowedAptPayload);
    tx.update(db.collection("sites").doc(siteId), {
      apartmentCount: currentSiteCount + 1,
    });
    tx.update(blockRef, {
      apartmentCount: currentBlockCount + 1,
    });
  });

  return { apartmentId: newAptRef.id };
});

export const deleteApartmentAtomic = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Oturum açmanız gerekiyor.");
  }

  const input = (request.data ?? {}) as { siteId?: unknown; apartmentId?: unknown };
  if (!isNonEmptyString(input.siteId) || !isNonEmptyString(input.apartmentId)) {
    throw new HttpsError("invalid-argument", "siteId ve apartmentId zorunludur.");
  }
  const siteId = input.siteId;
  const apartmentId = input.apartmentId;

  await db.runTransaction(async (tx) => {
    const siteData = await requireSiteAdmin(tx, request.auth!.uid, siteId);
    const aptRef = db.collection("apartments").doc(apartmentId);
    const aptSnap = await tx.get(aptRef);

    if (!aptSnap.exists || aptSnap.data()?.siteId !== siteId) {
      throw new HttpsError("not-found", "Daire bulunamadı.");
    }
    const aptData = aptSnap.data()!;
    if (isNonEmptyString(aptData.ownerId) || isNonEmptyString(aptData.tenantId)) {
      throw new HttpsError(
        "failed-precondition",
        "Daireye atanmış malik/kiracı varken silinemez."
      );
    }

    const blockId = aptData.blockId;
    const blockRef = isNonEmptyString(blockId)
      ? db.collection("blocks").doc(blockId)
      : null;
    const blockSnap = blockRef ? await tx.get(blockRef) : null;

    const currentSiteCount =
      typeof siteData.apartmentCount === "number" ? siteData.apartmentCount : 0;

    tx.delete(aptRef);
    tx.update(db.collection("sites").doc(siteId), {
      apartmentCount: Math.max(0, currentSiteCount - 1),
    });
    if (blockRef && blockSnap?.exists) {
      const currentBlockCount =
        typeof blockSnap.data()?.apartmentCount === "number"
          ? (blockSnap.data()!.apartmentCount as number)
          : 0;
      tx.update(blockRef, {
        apartmentCount: Math.max(0, currentBlockCount - 1),
      });
    }
  });

  return { deleted: true };
});

// =============================================================================
// 4. ATOMİK REZERVASYON ONAYI / REDDİ (KAPASİTE KONTROLÜ)
// Bileşik index: reservations (facilityId ASC, status ASC, endTime ASC)
// =============================================================================

export const reviewReservationAtomic = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Oturum açmanız gerekiyor.");
  }

  const input = (request.data ?? {}) as {
    siteId?: unknown;
    reservationId?: unknown;
    decision?: unknown;
    adminNote?: unknown;
  };
  if (
    !isNonEmptyString(input.siteId) ||
    !isNonEmptyString(input.reservationId) ||
    (input.decision !== "confirmed" && input.decision !== "rejected")
  ) {
    throw new HttpsError("invalid-argument", "Geçersiz parametre.");
  }
  const siteId = input.siteId;
  const reservationId = input.reservationId;
  const decision = input.decision;
  const adminNote =
    typeof input.adminNote === "string" ? input.adminNote.trim().slice(0, 500) : null;

  await db.runTransaction(async (tx) => {
    await requireSiteAdmin(tx, request.auth!.uid, siteId);

    const resRef = db.collection("reservations").doc(reservationId);
    const resSnap = await tx.get(resRef);
    if (!resSnap.exists || resSnap.data()?.siteId !== siteId) {
      throw new HttpsError("not-found", "Rezervasyon bulunamadı.");
    }
    const resData = resSnap.data()!;
    if (resData.status !== "pending") {
      throw new HttpsError(
        "failed-precondition",
        "Yalnızca bekleyen rezervasyonlar sonuçlandırılabilir."
      );
    }

    if (decision === "confirmed") {
      const facRef = db.collection("facilities").doc(String(resData.facilityId));
      const facSnap = await tx.get(facRef);
      if (!facSnap.exists || facSnap.data()?.isActive !== true) {
        throw new HttpsError("failed-precondition", "Tesis aktif değil.");
      }

      const maxCapacity = Number(facSnap.data()!.maxCapacity ?? 0);
      const startTime = resData.startTime as Timestamp;
      const endTime = resData.endTime as Timestamp;
      const requestedGuests = Number(resData.guestCount ?? 0);

      const overlappingQuery = db
        .collection("reservations")
        .where("facilityId", "==", resData.facilityId)
        .where("status", "==", "confirmed")
        .where("endTime", ">", startTime);

      const overlappingSnap = await tx.get(overlappingQuery);
      let usedCapacity = 0;
      for (const doc of overlappingSnap.docs) {
        if (doc.id === reservationId) continue;
        const other = doc.data();
        const otherStart = other.startTime as Timestamp | undefined;
        if (otherStart && otherStart.toMillis() < endTime.toMillis()) {
          usedCapacity += Number(other.guestCount ?? 0);
        }
      }

      if (usedCapacity + requestedGuests > maxCapacity) {
        throw new HttpsError(
          "resource-exhausted",
          "Seçilen zaman aralığında tesis kapasitesi yetersiz."
        );
      }
    }

    tx.update(resRef, {
      status: decision,
      adminNote,
      reviewedBy: request.auth!.uid,
      reviewedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  return { status: decision };
});
