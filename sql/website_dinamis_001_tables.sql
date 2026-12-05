-- Draft untuk review; belum dijalankan. Akses aplikasi akan dirancang terpisah.
BEGIN;

CREATE TABLE public.website_gallery_categories (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    key text NOT NULL UNIQUE CHECK (key ~ '^[a-z0-9]+(-[a-z0-9]+)*$' AND length(key) <= 80),
    name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 100),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.website_organization_positions (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    key text NOT NULL UNIQUE CHECK (key ~ '^[a-z0-9]+(-[a-z0-9]+)*$' AND length(key) <= 80),
    "group" text NOT NULL CHECK ("group" IN ('inti', 'divisi')),
    position_type text NOT NULL CHECK (position_type IN ('ketua', 'wakil', 'bendahara', 'sekretaris', 'ketua_divisi')),
    names text[] NOT NULL CHECK (
        cardinality(names) BETWEEN 1 AND 10
        AND array_ndims(names) = 1 AND array_lower(names, 1) = 1
        AND array_position(names, NULL) IS NULL
        AND length(array_to_string(names, '')) BETWEEN 1 AND 1000
    ),
    card_title text NOT NULL CHECK (length(btrim(card_title)) BETWEEN 1 AND 200),
    detail_title text NOT NULL CHECK (length(btrim(detail_title)) BETWEEN 1 AND 200),
    badge text CHECK (badge IS NULL OR length(btrim(badge)) BETWEEN 1 AND 100),
    quote text CHECK (quote IS NULL OR length(btrim(quote)) BETWEEN 1 AND 2000),
    motto text CHECK (motto IS NULL OR length(btrim(motto)) BETWEEN 1 AND 2000),
    image_key text CHECK (image_key IS NULL OR (length(image_key) <= 512 AND image_key ~ '^website/(organization|gallery)/[a-zA-Z0-9_-]+([.][a-zA-Z0-9]+)?$')),
    image_alt text CHECK (image_alt IS NULL OR length(btrim(image_alt)) BETWEEN 1 AND 300),
    fallback_icon text CHECK (fallback_icon IS NULL OR fallback_icon IN ('user', 'users', 'image', 'camera')),
    division_key text UNIQUE CHECK (division_key IS NULL OR (length(division_key) <= 80 AND division_key ~ '^[a-z0-9]+(-[a-z0-9]+)*$')),
    is_published boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CHECK (("group" = 'divisi') = (position_type = 'ketua_divisi')),
    CHECK (division_key IS NULL OR position_type = 'ketua_divisi')
);

CREATE TABLE public.website_gallery_items (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    gallery_date date NOT NULL CHECK (isfinite(gallery_date)),
    category_id bigint NOT NULL REFERENCES public.website_gallery_categories(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    period_text text CHECK (period_text IS NULL OR length(btrim(period_text)) BETWEEN 1 AND 200),
    card_title text NOT NULL CHECK (length(btrim(card_title)) BETWEEN 1 AND 200),
    card_description text CHECK (card_description IS NULL OR length(btrim(card_description)) BETWEEN 1 AND 2000),
    detail_title text NOT NULL CHECK (length(btrim(detail_title)) BETWEEN 1 AND 200),
    detail_description text CHECK (detail_description IS NULL OR length(btrim(detail_description)) BETWEEN 1 AND 5000),
    image_key text CHECK (image_key IS NULL OR (length(image_key) <= 512 AND image_key ~ '^website/(organization|gallery)/[a-zA-Z0-9_-]+([.][a-zA-Z0-9]+)?$')),
    thumbnail_key text CHECK (thumbnail_key IS NULL OR (length(thumbnail_key) <= 512 AND thumbnail_key ~ '^website/(organization|gallery)/[a-zA-Z0-9_-]+([.][a-zA-Z0-9]+)?$')),
    image_alt text CHECK (image_alt IS NULL OR length(btrim(image_alt)) BETWEEN 1 AND 300),
    fallback_icon text CHECK (fallback_icon IS NULL OR fallback_icon IN ('user', 'users', 'image', 'camera')),
    is_published boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CHECK (thumbnail_key IS NULL OR image_key IS NOT NULL)
);

CREATE INDEX website_gallery_items_category_id_idx ON public.website_gallery_items (category_id);
CREATE INDEX website_gallery_items_public_order_idx ON public.website_gallery_items (gallery_date DESC, created_at DESC, id DESC) WHERE is_published;

ALTER TABLE public.website_gallery_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.website_organization_positions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.website_gallery_items ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.website_gallery_categories, public.website_organization_positions, public.website_gallery_items FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.website_gallery_categories_id_seq, public.website_organization_positions_id_seq, public.website_gallery_items_id_seq FROM PUBLIC, anon, authenticated;

INSERT INTO public.website_gallery_categories (key, name) VALUES
    ('kegiatan', 'Kegiatan'),
    ('programming', 'Programming'),
    ('dkv', 'DKV'),
    ('fotografi', 'Fotografi');

COMMIT;
