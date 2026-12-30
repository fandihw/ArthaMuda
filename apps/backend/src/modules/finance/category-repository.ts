import type { PrismaClient } from "../../generated/prisma/client";

export type CategoryItem = {
  id: string;
  parent_id: string | null;
  name: string;
  icon_key: string;
};

export function listActiveCategories(database: Pick<PrismaClient, "$queryRaw">) {
  return database.$queryRaw<CategoryItem[]>`
    SELECT c.id, c.parent_id, c.name, c.icon_key
    FROM public.categories c
    LEFT JOIN public.categories parent ON parent.id = c.parent_id
    WHERE c.archived_at IS NULL AND parent.archived_at IS NULL
    ORDER BY COALESCE(parent.name, c.name), COALESCE(parent.id, c.id),
             (c.parent_id IS NOT NULL), c.name, c.id
  `;
}
