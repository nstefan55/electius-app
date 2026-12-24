-- better-auth 1.7.3+ više ne piše Account.issuer (1.7 upgrade guide), a NOT NULL
-- je rušio svaku registraciju i prvu Google prijavu: "Argument `issuer` is missing".
-- Samo ukidamo NOT NULL; postojeće vrijednosti ostaju. Nema indeksa na issuer.
ALTER TABLE "accounts" ALTER COLUMN "issuer" DROP NOT NULL;
