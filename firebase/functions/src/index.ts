import * as admin from "firebase-admin";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { onDocumentCreated, onDocumentWritten } from "firebase-functions/v2/firestore";

admin.initializeApp();

const db = admin.firestore();

const PUBLIC_PLAYER_FIELDS = new Set([
  "fullName",
  "jerseyName",
  "jerseyNumber",
  "dateOfBirth",
  "battingStyle",
  "bowlingStyle",
  "primaryRole",
  "battingPosition",
  "inspiration",
  "photoUrl",
]);

const PRIVATE_CONTACT_FIELDS = new Set(["phone", "emergencyContact"]);

function assertSuperAdmin(
  auth: { uid: string; token: Record<string, unknown> } | undefined
): void {
  if (!auth || auth.token.role !== "super_admin") {
    throw new HttpsError(
      "permission-denied",
      "Only the BEYOND 11 Super Admin (AK) can perform this action."
    );
  }
}

/**
 * Admin-only callable function to provision a new BEYOND 11 player account.
 * Self-registration is disabled; only AK can grant team access.
 */
export const createPlayerAccount = onCall(async (request) => {
  assertSuperAdmin(request.auth);

  const {
    email,
    password,
    fullName,
    jerseyName,
    jerseyNumber,
    primaryRole = "All-Rounder",
    battingStyle = "Right Handed",
    bowlingStyle = "Right-arm Medium",
    battingPosition = "Middle Order",
    dateOfBirth = null,
    inspiration = null,
    phone = null,
  } = request.data as {
    email?: string;
    password?: string;
    fullName?: string;
    jerseyName?: string;
    jerseyNumber?: number;
    primaryRole?: string;
    battingStyle?: string;
    bowlingStyle?: string;
    battingPosition?: string;
    dateOfBirth?: string | null;
    inspiration?: string | null;
    phone?: string | null;
  };

  if (!email || !password || !fullName || jerseyNumber === undefined) {
    throw new HttpsError(
      "invalid-argument",
      "email, password, fullName, and jerseyNumber are required."
    );
  }

  const normalizedEmail = email.trim().toLowerCase();
  const userRecord = await admin.auth().createUser({
    email: normalizedEmail,
    password,
    displayName: fullName.trim(),
  });

  // Always enforce 'player' role — never allow creating another super_admin.
  await admin.auth().setCustomUserClaims(userRecord.uid, {
    role: "player",
    jerseyNumber,
  });

  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();

  batch.set(db.collection("users").doc(userRecord.uid), {
    uid: userRecord.uid,
    email: normalizedEmail,
    displayName: fullName.trim(),
    role: "player",
    jerseyNumber,
    isActive: true,
    createdAt: now,
    createdBy: request.auth!.uid,
  });

  batch.set(db.collection("players").doc(userRecord.uid), {
    id: userRecord.uid,
    fullName: fullName.trim(),
    jerseyName: (jerseyName ?? fullName).trim(),
    jerseyNumber,
    dateOfBirth,
    primaryRole,
    battingStyle,
    bowlingStyle,
    battingPosition,
    inspiration,
    photoUrl: null,
    isActive: true,
    // Career stats start at zero and are only updated from published matches.
    totalMatches: 0,
    totalRuns: 0,
    highestScore: 0,
    battingAverage: 0.0,
    strikeRate: 0.0,
    totalWickets: 0,
    bowlingAverage: 0.0,
    economyRate: 0.0,
    bestBowling: "-",
    totalCatches: 0,
    createdAt: now,
    updatedAt: now,
  });

  batch.set(
    db.collection("players").doc(userRecord.uid).collection("private").doc("contact"),
    {
      email: normalizedEmail,
      phone,
      emergencyContact: null,
      updatedAt: now,
    }
  );

  batch.set(db.collection("audit_logs").doc(), {
    action: "CREATE_PLAYER_ACCOUNT",
    actorUid: request.auth!.uid,
    targetUid: userRecord.uid,
    jerseyNumber,
    timestamp: now,
  });

  await batch.commit();

  return { uid: userRecord.uid, role: "player" };
});

/**
 * Admin-only callable function to enable or disable a player's login access.
 */
export const setPlayerAccess = onCall(async (request) => {
  assertSuperAdmin(request.auth);

  const { uid, isActive } = request.data as { uid?: string; isActive?: boolean };
  if (!uid || typeof isActive !== "boolean") {
    throw new HttpsError("invalid-argument", "uid and isActive are required.");
  }

  if (uid === request.auth!.uid) {
    throw new HttpsError(
      "failed-precondition",
      "Super Admin cannot disable own account."
    );
  }

  await admin.auth().updateUser(uid, { disabled: !isActive });

  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection("users").doc(uid).update({ isActive, updatedAt: now });
  await db.collection("players").doc(uid).update({ isActive, updatedAt: now });
  await db.collection("audit_logs").doc().set({
    action: isActive ? "ENABLE_PLAYER_ACCESS" : "DISABLE_PLAYER_ACCESS",
    actorUid: request.auth!.uid,
    targetUid: uid,
    timestamp: now,
  });

  return { uid, isActive };
});

/**
 * Transactional Super Admin review of a player's profile modification request.
 * Prevents duplicate or conflicting approvals and maintains complete audit history.
 */
export const reviewProfileEditRequest = onCall(async (request) => {
  assertSuperAdmin(request.auth);

  const { requestId, decision, rejectionReason } = request.data as {
    requestId?: string;
    decision?: "approved" | "rejected";
    rejectionReason?: string;
  };

  if (!requestId || (decision !== "approved" && decision !== "rejected")) {
    throw new HttpsError(
      "invalid-argument",
      "requestId and valid decision ('approved' | 'rejected') are required."
    );
  }

  const requestRef = db.collection("profile_edit_requests").doc(requestId);
  const now = admin.firestore.FieldValue.serverTimestamp();

  await db.runTransaction(async (tx) => {
    const reqSnap = await tx.get(requestRef);
    if (!reqSnap.exists) {
      throw new HttpsError("not-found", "Profile edit request not found.");
    }

    const reqData = reqSnap.data()!;
    if (reqData.status !== "pending") {
      throw new HttpsError(
        "failed-precondition",
        `Request has already been ${reqData.status}.`
      );
    }

    const playerId = reqData.playerId as string;
    const changes = (reqData.changes ?? {}) as Record<string, unknown>;
    const previousValues = (reqData.previousValues ?? {}) as Record<string, unknown>;

    const playerRef = db.collection("players").doc(playerId);
    const contactRef = playerRef.collection("private").doc("contact");
    const userRef = db.collection("users").doc(playerId);

    if (decision === "approved") {
      const publicUpdates: Record<string, unknown> = {};
      const privateUpdates: Record<string, unknown> = {};

      for (const [key, value] of Object.entries(changes)) {
        if (PUBLIC_PLAYER_FIELDS.has(key)) {
          publicUpdates[key] = value;
        } else if (PRIVATE_CONTACT_FIELDS.has(key)) {
          privateUpdates[key] = value;
        }
      }

      if (Object.keys(publicUpdates).length > 0) {
        publicUpdates.updatedAt = now;
        tx.update(playerRef, publicUpdates);
      }

      if (Object.keys(privateUpdates).length > 0) {
        privateUpdates.updatedAt = now;
        tx.set(contactRef, privateUpdates, { merge: true });
      }

      const userUpdates: Record<string, unknown> = {};
      if (typeof publicUpdates.fullName === "string") {
        userUpdates.displayName = publicUpdates.fullName;
      }
      if (typeof publicUpdates.jerseyNumber === "number") {
        userUpdates.jerseyNumber = publicUpdates.jerseyNumber;
      }
      if (typeof publicUpdates.photoUrl === "string") {
        userUpdates.photoUrl = publicUpdates.photoUrl;
      }
      if (Object.keys(userUpdates).length > 0) {
        userUpdates.updatedAt = now;
        tx.update(userRef, userUpdates);
      }
    }

    tx.update(requestRef, {
      status: decision,
      reviewedBy: request.auth!.uid,
      reviewedAt: now,
      rejectionReason:
        decision === "rejected" ? (rejectionReason?.trim() || null) : null,
    });

    const auditRef = db.collection("audit_logs").doc();
    tx.set(auditRef, {
      action:
        decision === "approved"
          ? "PROFILE_EDIT_APPROVED"
          : "PROFILE_EDIT_REJECTED",
      actorUid: request.auth!.uid,
      targetUid: playerId,
      requestId,
      previousValues,
      newValues: changes,
      rejectionReason:
        decision === "rejected" ? (rejectionReason?.trim() || null) : null,
      timestamp: now,
    });

    const notifRef = db.collection("notifications").doc();
    tx.set(notifRef, {
      recipientId: playerId,
      title:
        decision === "approved"
          ? "Profile Update Approved"
          : "Profile Update Rejected",
      body:
        decision === "approved"
          ? "Your BEYOND 11 profile changes have been approved by Super Admin AK."
          : rejectionReason?.trim()
            ? `Your profile update was rejected: ${rejectionReason.trim()}`
            : "Your profile update request was rejected by Super Admin AK.",
      type: "profile_review",
      requestId,
      isRead: false,
      createdAt: now,
    });
  });

  return { requestId, status: decision };
});

/**
 * Notifies Super Admin AK in-app whenever a player submits a profile edit request.
 */
export const onProfileEditRequestCreated = onDocumentCreated(
  "profile_edit_requests/{requestId}",
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    const admins = await db
      .collection("users")
      .where("role", "==", "super_admin")
      .limit(1)
      .get();

    if (admins.empty) return;

    const adminUid = admins.docs[0].id;
    const playerName = (data.playerName as string | undefined) ?? "A player";

    await db.collection("notifications").add({
      recipientId: adminUid,
      title: "New Profile Approval Request",
      body: `${playerName} submitted profile changes for your review.`,
      type: "profile_request_submitted",
      requestId: event.params.requestId,
      isRead: false,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  }
);

/**
 * Sends an FCM push notification to the BEYOND 11 team topic when an
 * announcement is published with sendPushNotification = true.
 * Uses a Firestore transaction on pushSent to prevent duplicate notifications.
 */
export const onAnnouncementCreated = onDocumentCreated(
  "announcements/{announcementId}",
  async (event) => {
    const announcementId = event.params.announcementId;
    const data = event.data?.data();
    if (!data || data.sendPushNotification !== true) return;

    const ref = db.collection("announcements").doc(announcementId);
    const shouldSend = await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (!snap.exists) return false;
      if (snap.data()?.pushSent === true) return false;
      tx.update(ref, { pushSent: true });
      return true;
    });

    if (!shouldSend) return;

    const title = (data.title as string | undefined) ?? "BEYOND 11 Update";
    const category = (data.category as string | undefined) ?? "Announcement";
    const description = (data.description as string | undefined) ?? "";

    await admin.messaging().send({
      topic: "beyond11_team",
      notification: {
        title: `[${category}] ${title}`,
        body: description.length > 140
          ? `${description.substring(0, 137)}...`
          : description,
      },
      data: {
        type: "announcement",
        targetId: announcementId,
      },
      android: {
        notification: {
          channelId: "beyond11_team_updates",
        },
      },
    });
  }
);

/**
 * Notifies players via FCM when a match is created, rescheduled, or cancelled.
 */
export const onMatchWritten = onDocumentWritten(
  "matches/{matchId}",
  async (event) => {
    const matchId = event.params.matchId;
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!after) return;

    const opponent = (after.opponent as string | undefined) ?? "Opponent";
    const venue = (after.venue as string | undefined) ?? "TBD";
    let title = "";
    let body = "";

    if (!before) {
      title = `New Match Scheduled: BEYOND 11 vs ${opponent}`;
      body = `Venue: ${venue} • ${after.overs ?? ""} Overs`;
    } else if (before.status !== "cancelled" && after.status === "cancelled") {
      title = `Match Cancelled: BEYOND 11 vs ${opponent}`;
      body = `The match scheduled at ${venue} has been cancelled.`;
    } else {
      const beforeDate = before.matchDate?.toMillis?.() ?? 0;
      const afterDate = after.matchDate?.toMillis?.() ?? 0;
      const rescheduled =
        beforeDate !== afterDate || before.venue !== after.venue;
      if (!rescheduled) return;
      title = `Match Rescheduled: BEYOND 11 vs ${opponent}`;
      body = `Updated venue: ${venue}`;
    }

    await admin.messaging().send({
      topic: "beyond11_team",
      notification: { title, body },
      data: {
        type: "match",
        targetId: matchId,
      },
      android: {
        notification: {
          channelId: "beyond11_team_updates",
        },
      },
    });
  }
);
