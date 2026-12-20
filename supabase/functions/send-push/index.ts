// Edge Function: send-push
// Called by a Database Webhook on INSERT into public.notifications.
// 1) sends an FCM push to every device token of the notified user
// 2) for Bawh matches with wants_email = true, also sends an e-mail (Resend)
//
// Secrets (supabase secrets set ...):
//   FCM_SERVICE_ACCOUNT  full JSON of a Firebase service account (Project settings > Service accounts)
//   RESEND_API_KEY       (optional) for e-mail; MAIL_FROM e.g. "Nadim <bawh@yourdomain.com>"
//   APP_URL              (optional) link inside the e-mail
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided automatically.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { SignJWT, importPKCS8 } from "https://esm.sh/jose@5.9.6";

const sb = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

function sentence(type: string, name: string): string {
  switch (type) {
    case "like": return `${name} أعجب بمنشورك`;
    case "comment": return `${name} علّق على منشورك`;
    case "reply": return `${name} ردّ على تعليقك`;
    case "follow": return `${name} بدأ بمتابعتك`;
    case "mention": return `${name} ذكرك`;
    case "friend_request": return `${name} أرسل لك طلب صداقة`;
    case "friend_accept": return `${name} قبل طلب صداقتك`;
    case "story_reaction": return `${name} تفاعل مع قصتك`;
    case "bawh_match": return `تطابقت رغبتك في بوح مع ${name} 💌 الدردشة مفتوحة الآن`;
    default: return `${name} - إشعار جديد`;
  }
}

async function fcmAccessToken(sa: any): Promise<string> {
  const key = await importPKCS8(sa.private_key, "RS256");
  const jwt = await new SignJWT({ scope: "https://www.googleapis.com/auth/firebase.messaging" })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(sa.client_email)
    .setSubject(sa.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt()
    .setExpirationTime("55m")
    .sign(key);
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  return (await r.json()).access_token;
}

Deno.serve(async (req) => {
  try {
    const payload = await req.json();
    const rec = payload.record;
    if (!rec || payload.type !== "INSERT") return new Response("ignored");

    const { data: actor } = await sb.from("profiles").select("name").eq("id", rec.actor_id).maybeSingle();
    const name = actor?.name ?? "شخص ما";
    const text = sentence(rec.type, name);

    // ---- push ----
    const saRaw = Deno.env.get("FCM_SERVICE_ACCOUNT");
    if (saRaw) {
      const sa = JSON.parse(saRaw);
      const { data: tokens } = await sb.from("device_tokens").select("token").eq("user_id", rec.user_id);
      if (tokens && tokens.length) {
        const access = await fcmAccessToken(sa);
        for (const t of tokens) {
          const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
            method: "POST",
            headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
            body: JSON.stringify({
              message: {
                token: t.token,
                notification: { title: rec.type === "bawh_match" ? "بوح 💌" : "نديم", body: text },
                data: { type: rec.type, actor_id: rec.actor_id },
                android: { priority: "HIGH" },
              },
            }),
          });
          // remove dead tokens
          if (r.status === 404 || r.status === 400) {
            await sb.from("device_tokens").delete().eq("token", t.token);
          }
        }
      }
    }

    // ---- e-mail for Bawh matches (only if the user ticked the option) ----
    const resend = Deno.env.get("RESEND_API_KEY");
    if (rec.type === "bawh_match" && rec.wants_email && resend) {
      const { data: u } = await sb.auth.admin.getUserById(rec.user_id);
      const to = u?.user?.email;
      if (to) {
        const app = Deno.env.get("APP_URL") ?? "";
        await fetch("https://api.resend.com/emails", {
          method: "POST",
          headers: { Authorization: `Bearer ${resend}`, "Content-Type": "application/json" },
          body: JSON.stringify({
            from: Deno.env.get("MAIL_FROM") ?? "Nadim <onboarding@resend.dev>",
            to,
            subject: "💌 تطابق في بوح",
            html: `<div dir="rtl" style="font-family:Arial,sans-serif;font-size:16px;line-height:1.7">
              <h2>💌 بوح</h2>
              <p>${text}</p>
              <p>افتح التطبيق لتجد الدردشة جاهزة.</p>
              ${app ? `<p><a href="${app}">فتح نديم</a></p>` : ""}
            </div>`,
          }),
        });
      }
    }
    return new Response("ok");
  } catch (e) {
    return new Response(String(e), { status: 500 });
  }
});
