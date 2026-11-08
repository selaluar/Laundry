-- Laundry Isih Express: satuan tambahan untuk layanan lain
-- (misalnya cuci sepatu per pasang, cuci karpet per meter persegi).
-- Jalankan SETELAH 0002, dan SEBELUM 0004 (sebagai query terpisah).
alter type public.satuan add value if not exists 'pasang';
alter type public.satuan add value if not exists 'm2';
