-- DRAFT BELUM DIUJI. DESTRUKTIF: menghapus seluruh voting dan suara.
-- Jangan jalankan tanpa persetujuan eksplisit, backup dan uji restore terisolasi.
-- Hentikan trafik dan transaksi voting; inventarisasi dependensi terlebih dahulu.
-- Tanpa CASCADE/IF EXISTS: dependensi atau skema berbeda menggagalkan transaksi seluruhnya.
-- Urutan menghapus RPC, helper lalu tabel; rollback tidak menghapus backup atau log.
BEGIN;
DROP FUNCTION public.voting_named_ballots(text,bigint,integer,integer);
DROP FUNCTION public.voting_detail(text,bigint);
DROP FUNCTION public.voting_list(text,integer,integer);
DROP FUNCTION public.voting_delete(text,bigint,boolean);
DROP FUNCTION public.voting_close(text,bigint);
DROP FUNCTION public.voting_cast(text,bigint,bigint[],bigint);
DROP FUNCTION public.voting_save(text,bigint,text,text[],timestamptz,timestamptz,integer,text,boolean);
DROP FUNCTION private.voting_actor_(text,boolean);
DROP TABLE public.voting_selections;
DROP TABLE public.voting_ballots;
DROP TABLE public.voting_options;
DROP TABLE public.voting_polls;
COMMIT;
