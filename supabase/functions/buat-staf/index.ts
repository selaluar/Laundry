// Edge Function: pemilik membuat akun staf (kasir) dari aplikasi.
// Hanya akun dengan peran 'pemilik' yang aktif yang boleh memanggil fungsi ini.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jawab(status: number, isi: Record<string, unknown>) {
  return new Response(JSON.stringify(isi), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return jawab(405, { error: "Gunakan POST" });

  const url = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  // 1. Pastikan pemanggil adalah pemilik yang aktif
  const pemanggil = createClient(url, anonKey, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: userData, error: userErr } = await pemanggil.auth.getUser();
  if (userErr || !userData.user) return jawab(401, { error: "Silakan masuk dulu" });

  const { data: saya } = await pemanggil
    .from("staf")
    .select("peran, aktif")
    .eq("user_id", userData.user.id)
    .maybeSingle();
  if (!saya || saya.peran !== "pemilik" || !saya.aktif) {
    return jawab(403, { error: "Hanya pemilik yang bisa membuat akun staf" });
  }

  // 2. Periksa isian
  let body: { nama?: string; email?: string; sandi?: string };
  try {
    body = await req.json();
  } catch {
    return jawab(400, { error: "Data tidak valid" });
  }
  const nama = (body.nama ?? "").trim();
  const email = (body.email ?? "").trim().toLowerCase();
  const sandi = body.sandi ?? "";
  if (!nama) return jawab(400, { error: "Nama wajib diisi" });
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return jawab(400, { error: "Format email belum benar" });
  if (sandi.length < 6) return jawab(400, { error: "Kata sandi minimal 6 karakter" });

  // 3. Buat akun (langsung terkonfirmasi) dan aktifkan sebagai kasir
  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
  const { data: dibuat, error: buatErr } = await admin.auth.admin.createUser({
    email,
    password: sandi,
    email_confirm: true,
    user_metadata: { nama },
  });
  if (buatErr || !dibuat.user) {
    const pesan = (buatErr?.message ?? "").toLowerCase().includes("already")
      ? "Email ini sudah dipakai akun lain"
      : buatErr?.message ?? "Gagal membuat akun";
    return jawab(400, { error: pesan });
  }

  const { error: aktifErr } = await admin
    .from("staf")
    .update({ aktif: true, nama })
    .eq("user_id", dibuat.user.id);
  if (aktifErr) return jawab(500, { error: "Akun dibuat, tapi gagal diaktifkan: " + aktifErr.message });

  return jawab(200, { user_id: dibuat.user.id, email, nama });
});
