-- =============================================
-- CORREÇÃO: motoristas nunca entravam no sistema de
-- corridas sob demanda (users_profile / driver_profiles_v2)
-- =============================================
--
-- O trigger on_auth_user_created (handle_new_user) só criava a linha em
-- public.driver_profiles (schema V1, corridas agendadas). A API de
-- matching (api-driver-online, api-driver-location, api-driver-offers)
-- depende de public.users_profile e public.driver_profiles_v2 (schema V2).
--
-- Resultado antes desta migration: TODO motorista cadastrado pelo app
-- (inclusive os já existentes) recebia 403 "Only drivers can use this
-- endpoint" ao tentar ficar online, e nunca aparecia para o motor de
-- matching — ou seja, o recurso de "corridas sob demanda" (RideOffersPanel)
-- estava inacessível para qualquer motorista real.
--
-- Esta migration:
--   1) Atualiza handle_new_user() para também popular users_profile e
--      driver_profiles_v2 em todo novo cadastro.
--   2) Faz o backfill dos motoristas que já existiam em driver_profiles.

-- 1) Atualiza a função de novo cadastro
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.driver_profiles (user_id, name, email)
  VALUES (NEW.id, COALESCE(NEW.raw_user_meta_data->>'name', 'Motorista'), NEW.email);

  INSERT INTO public.users_profile (id, role, full_name, phone)
  VALUES (
    NEW.id,
    'driver',
    COALESCE(NEW.raw_user_meta_data->>'name', 'Motorista'),
    NEW.raw_user_meta_data->>'phone'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.driver_profiles_v2 (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- 2) Backfill de motoristas já cadastrados antes desta correção
INSERT INTO public.users_profile (id, role, full_name, phone)
SELECT dp.user_id, 'driver', dp.name, dp.phone
FROM public.driver_profiles dp
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.driver_profiles_v2 (user_id)
SELECT dp.user_id
FROM public.driver_profiles dp
ON CONFLICT (user_id) DO NOTHING;
