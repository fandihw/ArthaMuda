BEGIN;

-- Serialize the empty-catalog check with concurrent writers while allowing reads.
LOCK TABLE public.categories IN SHARE ROW EXCLUSIVE MODE;
DO $guard$
BEGIN
    IF EXISTS (SELECT 1 FROM public.categories) THEN
        RAISE EXCEPTION 'Initial catalog requires an empty categories table';
    END IF;
END
$guard$;

INSERT INTO public.categories (id, parent_id, name, name_key, icon_key, color_key) VALUES
    ('1ff2f41c-9c22-40af-a756-1d94e9550af0', NULL, 'Belanja', 'belanja', 'bag', 'purple'),
    ('9e943af2-792b-44a4-87d1-5df915c0acb9', NULL, 'Hiburan', 'hiburan', 'clapperboard', 'yellow'),
    ('6767ae95-3089-44e7-a6a8-dd32670aacbb', NULL, 'Keluarga', 'keluarga', 'home', 'cyan'),
    ('5208edf4-0156-410f-bebd-b4a573b9d059', NULL, 'Kesehatan', 'kesehatan', 'heart', 'pink'),
    ('bbb16638-43d2-43fd-80f1-183ab8120b7f', NULL, 'Makan & Minum', 'makan & minum', 'food', 'red'),
    ('baa515a6-c16d-46ff-a55c-594fb102bcc6', NULL, 'Pendidikan', 'pendidikan', 'book', 'violet'),
    ('caa8575d-b4db-4dfa-a09d-25c0ec2d3960', NULL, 'Tabungan', 'tabungan', 'money', 'indigo'),
    ('dad769a8-5d13-4cde-9d03-74e360be7383', NULL, 'Tagihan', 'tagihan', 'document', 'yellow'),
    ('de9ce7eb-b854-4f28-9ca5-3866ee5132d3', NULL, 'Top up', 'top up', 'money_plus', 'green'),
    ('5f751684-939d-458d-8aa5-03ad64d51e67', NULL, 'Transportasi', 'transportasi', 'car', 'gray'),
    ('ca5d7039-1a42-4c3e-9c78-362b117b8b48', NULL, 'Lainnya', 'lainnya', 'more', 'peach');

INSERT INTO public.categories (id, parent_id, name, name_key, icon_key, color_key) VALUES
    ('946f7679-aeff-456b-8196-3811e9ca9a1a', '1ff2f41c-9c22-40af-a756-1d94e9550af0', 'Pakaian', 'pakaian', 'bag', 'purple'),
    ('9ea63843-0b74-4eb7-8ba3-4f3f2873ea04', '1ff2f41c-9c22-40af-a756-1d94e9550af0', 'Gadget & Elektronik', 'gadget & elektronik', 'bag', 'purple'),
    ('3c3ede8c-c86f-4754-9d16-955d0213dcce', '9e943af2-792b-44a4-87d1-5df915c0acb9', 'Konser', 'konser', 'clapperboard', 'yellow'),
    ('fa6abd31-a1a4-4c0e-8e88-e35caa7bdeb8', '9e943af2-792b-44a4-87d1-5df915c0acb9', 'Game', 'game', 'clapperboard', 'yellow'),
    ('224e33b6-1369-4266-b04a-f52a8da6475a', '9e943af2-792b-44a4-87d1-5df915c0acb9', 'Hang Out', 'hang out', 'clapperboard', 'yellow'),
    ('345b5bd8-c139-4c69-87c0-c4547356a71a', '9e943af2-792b-44a4-87d1-5df915c0acb9', 'Hobi', 'hobi', 'clapperboard', 'yellow'),
    ('e95a6d15-d68e-4044-b7e1-45a023fb3783', '9e943af2-792b-44a4-87d1-5df915c0acb9', 'Musik/Film', 'musik/film', 'clapperboard', 'yellow'),
    ('d7331890-997a-4083-a7ce-7139eba579c7', '9e943af2-792b-44a4-87d1-5df915c0acb9', 'Streaming Services', 'streaming services', 'clapperboard', 'yellow'),
    ('541be48a-f8b9-4acb-8b0c-c13a873d369d', '9e943af2-792b-44a4-87d1-5df915c0acb9', 'Liburan', 'liburan', 'clapperboard', 'yellow'),
    ('98ed5632-623e-4923-bacf-c8d7c9f16561', '6767ae95-3089-44e7-a6a8-dd32670aacbb', 'Anak', 'anak', 'home', 'cyan'),
    ('f5be998e-d31e-4c6c-89a7-7582dc0dec33', '6767ae95-3089-44e7-a6a8-dd32670aacbb', 'Biaya ART', 'biaya art', 'home', 'cyan'),
    ('bbb70978-eda4-41e9-9581-7c1fc9b0171a', '6767ae95-3089-44e7-a6a8-dd32670aacbb', 'Laundry', 'laundry', 'home', 'cyan'),
    ('b417584b-4d17-4a6d-b0aa-0b5acdd1b78a', '6767ae95-3089-44e7-a6a8-dd32670aacbb', 'Orang Tua', 'orang tua', 'home', 'cyan'),
    ('5732c8f3-54e9-442b-b327-871e32442fec', '6767ae95-3089-44e7-a6a8-dd32670aacbb', 'Peliharaan', 'peliharaan', 'home', 'cyan'),
    ('d3d19307-57c6-41c9-a4e0-1828926743d2', '6767ae95-3089-44e7-a6a8-dd32670aacbb', 'Renovasi', 'renovasi', 'home', 'cyan'),
    ('5db84484-9e90-41d2-a780-b91fb6f978ab', '5208edf4-0156-410f-bebd-b4a573b9d059', 'Obat', 'obat', 'heart', 'pink'),
    ('53bf4c4f-fcf1-4eec-ad1a-c8a88d233597', '5208edf4-0156-410f-bebd-b4a573b9d059', 'Gym', 'gym', 'heart', 'pink'),
    ('f18c5315-2a6c-4c56-90e0-0d0664157d6c', '5208edf4-0156-410f-bebd-b4a573b9d059', 'Biaya Medis', 'biaya medis', 'heart', 'pink'),
    ('db7b3b1f-fb8a-4ce5-b328-316dca4e9af5', '5208edf4-0156-410f-bebd-b4a573b9d059', 'Personal Care', 'personal care', 'heart', 'pink'),
    ('99a7a9e8-c97a-4a91-8f4e-c204b8501a24', '5208edf4-0156-410f-bebd-b4a573b9d059', 'Sports', 'sports', 'heart', 'pink'),
    ('063266b2-17b5-4c36-bb7f-3b1f39e135ef', 'bbb16638-43d2-43fd-80f1-183ab8120b7f', 'Cafe', 'cafe', 'food', 'red'),
    ('62ef0de7-e8a1-4471-9d1c-8c0658a37e83', 'bbb16638-43d2-43fd-80f1-183ab8120b7f', 'Restoran', 'restoran', 'food', 'red'),
    ('c177f0a9-4a83-4b5a-b861-30dcb8fabfcb', 'bbb16638-43d2-43fd-80f1-183ab8120b7f', 'Take Out', 'take out', 'food', 'red'),
    ('8224fc0b-cfa0-46fb-b121-46626bc4aaff', 'baa515a6-c16d-46ff-a55c-594fb102bcc6', 'Buku', 'buku', 'book', 'violet'),
    ('a290ae90-543c-4bdf-aa04-bba8c994f1c6', 'baa515a6-c16d-46ff-a55c-594fb102bcc6', 'Biaya Pendidikan', 'biaya pendidikan', 'book', 'violet'),
    ('ab47875e-1f93-4741-8a3d-1aa4c0fddade', 'caa8575d-b4db-4dfa-a09d-25c0ec2d3960', 'Gaji', 'gaji', 'money', 'indigo'),
    ('f9d3dad1-63cd-47e0-a998-910dc3055c3f', 'caa8575d-b4db-4dfa-a09d-25c0ec2d3960', 'Pendidikan', 'pendidikan', 'money', 'indigo'),
    ('a567f586-9e06-42c9-ac66-f18839aa59aa', 'caa8575d-b4db-4dfa-a09d-25c0ec2d3960', 'Dana Darurat', 'dana darurat', 'money', 'indigo'),
    ('bc03b8ad-63d2-4036-b1da-0a8927709b6c', 'caa8575d-b4db-4dfa-a09d-25c0ec2d3960', 'Rumah/Apartemen', 'rumah/apartemen', 'money', 'indigo'),
    ('f7d7a713-2eb7-43ff-995f-2740b1982e78', 'caa8575d-b4db-4dfa-a09d-25c0ec2d3960', 'Investasi', 'investasi', 'money', 'indigo'),
    ('e79efa4b-ffb1-4741-864e-13de89a9f129', 'caa8575d-b4db-4dfa-a09d-25c0ec2d3960', 'Dana Pensiun', 'dana pensiun', 'money', 'indigo'),
    ('1150834d-24d9-4a31-8446-dead3160986d', 'caa8575d-b4db-4dfa-a09d-25c0ec2d3960', 'Dana Liburan', 'dana liburan', 'money', 'indigo'),
    ('06aa213e-2e38-455c-b883-fb6f153267df', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Listrik', 'listrik', 'document', 'yellow'),
    ('1cfb221f-063f-40fd-9d15-682f2b2a1013', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Gas', 'gas', 'document', 'yellow'),
    ('b2fe430a-9c09-4b7d-851e-82cbc543c0c5', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Asuransi', 'asuransi', 'document', 'yellow'),
    ('8e22e5e7-9134-4938-809a-a68f22d56d9a', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Internet', 'internet', 'document', 'yellow'),
    ('2e035755-38d7-4105-8d80-1c6a4813d2f2', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Paket Data', 'paket data', 'document', 'yellow'),
    ('974b03c2-5b1c-4419-9b29-d85ca5db34b7', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Sewa', 'sewa', 'document', 'yellow'),
    ('90916721-4fd7-4991-b063-c727c09769f1', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Langganan', 'langganan', 'document', 'yellow'),
    ('d3d640ae-ba0f-4b14-86eb-a034367cd5ee', 'dad769a8-5d13-4cde-9d03-74e360be7383', 'Air', 'air', 'document', 'yellow'),
    ('9c822866-dc7c-4ff5-ace3-5ee8974a41bd', 'de9ce7eb-b854-4f28-9ca5-3866ee5132d3', 'GoPay', 'gopay', 'money_plus', 'green'),
    ('e99ca51a-48ad-4250-b557-dc317dc124c9', 'de9ce7eb-b854-4f28-9ca5-3866ee5132d3', 'DANA', 'dana', 'money_plus', 'green'),
    ('1ea1e67e-4b4a-4cff-9176-beb91e41afac', 'de9ce7eb-b854-4f28-9ca5-3866ee5132d3', 'ShopeePay', 'shopeepay', 'money_plus', 'green'),
    ('75f75d2e-4083-43cf-9822-ba67e2a5836d', 'de9ce7eb-b854-4f28-9ca5-3866ee5132d3', 'OVO', 'ovo', 'money_plus', 'green'),
    ('31fef9b6-687b-48aa-87ba-c1b1b2e5ed25', '5f751684-939d-458d-8aa5-03ad64d51e67', 'Bensin', 'bensin', 'car', 'gray'),
    ('12c753b6-bb10-4d45-91b8-8fa75fff7568', '5f751684-939d-458d-8aa5-03ad64d51e67', 'Biaya Parkir', 'biaya parkir', 'car', 'gray'),
    ('1ea88fe6-c403-4351-9313-71ddd8734bb3', '5f751684-939d-458d-8aa5-03ad64d51e67', 'Transportasi Umum', 'transportasi umum', 'car', 'gray'),
    ('e2ee2a77-3615-46b2-8292-80b1bb16c7e7', '5f751684-939d-458d-8aa5-03ad64d51e67', 'Taxi/Ojol', 'taxi/ojol', 'car', 'gray'),
    ('7f9cde80-47cb-4f6c-bfc5-c7c1b9b2123a', '5f751684-939d-458d-8aa5-03ad64d51e67', 'Perawatan Kendaraan', 'perawatan kendaraan', 'car', 'gray'),
    ('6a6b8838-7c7a-475e-8d14-101d683a76c3', '5f751684-939d-458d-8aa5-03ad64d51e67', 'Tarif Perjalanan', 'tarif perjalanan', 'car', 'gray'),
    ('c8a706bb-3bc7-4b77-922a-24b64be318ce', 'ca5d7039-1a42-4c3e-9c78-362b117b8b48', 'Tarik Tunai', 'tarik tunai', 'more', 'peach'),
    ('e32acc15-a164-40eb-a2b7-a2ff0868c9c6', 'ca5d7039-1a42-4c3e-9c78-362b117b8b48', 'Pajak', 'pajak', 'more', 'peach');

COMMIT;
