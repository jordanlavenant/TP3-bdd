# TP 3 : SQL et PL/pgSQL

LAVENANT Jordan - APP3 IIM

## 1. Fonctions et déclencheurs

### 1.1 Gestion des stocks de vins

#### 1. Modifiez la table vin pour ajouter un champ stock correspondant à la quantité de bouteilles disponibles. Cette quantité ne peut être négative

```sql
ALTER TABLE vin ADD COLUMN stock INTEGER DEFAULT 0 NOT NULL;
```

#### 2. Creez une fonction permettant d'initialiser le stock d'un vin à une quantité donnée. On lève une exception si la quantité est négative

```sql
CREATE OR REPLACE FUNCTION
f_initialise_stock_vin(num_vin INTEGER, qte INTEGER)
RETURNS void AS $fisv$
    BEGIN
        UPDATE vin
        SET stock = qte
        WHERE n_vin = num_vin;
    END;
$fisv$ LANGUAGE plpgsql;
```

#### 3. Créez une fonction permettant d'initialiser le stock à 24 bouteilles pour tous les vins.

```sql
CREATE OR REPLACE FUNCTION f_initialise_stock()
RETURNS void AS $fis$
    DECLARE
        vins CURSOR FOR SELECT n_vin FROM vin;
    BEGIN
        FOR v IN vins LOOP
            EXECUTE f_initialise_stock_vin(v.n_vin, 24);
        END LOOP;
    END;
$fis$ LANGUAGE plpgsql;
```

#### 4. Créez un déclencheur qui vérifie, avant qu'une commande ne soit validée, que la quantité de vin disponible est suffisante. Dans le cas contraire, une exception doit être levée

```sql
CREATE OR REPLACE FUNCTION f_verifie_stock () RETURNS TRIGGER AS
$fvs$
    DECLARE
        STOCK_DISPONIBLE INTEGER;
    BEGIN
        SELECT stock INTO STOCK_DISPONIBLE
        FROM vin
        WHERE n_vin = NEW.n_vin;

        IF STOCK_DISPONIBLE < NEW.c_qte THEN
            RAISE EXCEPTION 'Stock insuffisant pour le vin %. Stock disponible: %, Quantité demandée: %',
                NEW.n_vin, STOCK_DISPONIBLE, NEW.c_qte;
        END IF;

        RETURN NEW;
    END;
$fvs$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS d_verifie_stock ON commande;
CREATE TRIGGER d_verifie_stock
BEFORE INSERT OR UPDATE ON commande
FOR EACH ROW
EXECUTE PROCEDURE f_verifie_stock();
```

#### 5. Reprenez le déclencheur précédent en diminuant également la quantité de vins disponible chaque fois qu'un vin peut être commandé

```sql
CREATE OR REPLACE FUNCTION f_diminue_stock () RETURNS TRIGGER AS
$fds$
    DECLARE
        STOCK_DISPONIBLE INTEGER;
        NEW_STOCK INTEGER;
    BEGIN
        SELECT stock INTO STOCK_DISPONIBLE
        FROM vin
        WHERE n_vin = NEW.n_vin;

        IF STOCK_DISPONIBLE < NEW.c_qte THEN
            RAISE EXCEPTION 'Stock insuffisant pour le vin %. Stock disponible: %, Quantité demandée: %',
                NEW.n_vin, STOCK_DISPONIBLE, NEW.c_qte;
        ELSE
            NEW_STOCK := STOCK_DISPONIBLE - NEW.c_qte;
            UPDATE vin
            SET stock = NEW_STOCK
            WHERE n_vin = NEW.n_vin;
        END IF;

        RETURN NEW;
    END;
$fds$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS d_diminue_stock ON commande;
CREATE TRIGGER d_diminue_stock
AFTER INSERT OR UPDATE ON commande
FOR EACH ROW
EXECUTE PROCEDURE f_diminue_stock();
```

### 1.2 Calcul d'attributs dérivés (fichier `millesime.sql`)

#### 1. Créez un miroir de la table vin, que l'on appellera par exemple vin m, dont le schéma et les contraintes sont les mêmes que pour vin, à l'exception de l'attribut `n_vin` qui sera de type TEXT. Vous pouvez réutiliser une partie du script create vins.sql du précèdent TP

```sql
DROP TABLE IF EXISTS vin_m;
CREATE TABLE vin_m(
    n_vin TEXT,
    cru VARCHAR(20) CONSTRAINT nn_cru NOT NULL,
    millesime INTEGER CONSTRAINT nn_millesime NOT NULL,
    region VARCHAR(15),
    n_viticulteur INTEGER CONSTRAINT fk_nn_n_viticulteur_m NOT NULL,
    CONSTRAINT pk_vin_m PRIMARY KEY(n_vin),
    CONSTRAINT ck_vin_m UNIQUE(cru, millesime, n_viticulteur),
    CONSTRAINT fk_viticulteur_m FOREIGN KEY (n_viticulteur) REFERENCES
    viticulteur(n_viticulteur),
    CONSTRAINT dom_millesime_m CHECK(millesime > 1970 AND millesime <
    2012)
);
```

#### 2. Créez une fonction, qui pour chaque tuple présent dans la table vin, remplit la table `vin_m` avec les informations correspondantes en prenant soin d'intégrer à la clé primaire l'information concernant le millésime.

Pour construire la clé de `vin_m`, on part des hypothèses suivantes, actuellement vérifiées dans notre base de données :

- le numéro du vin est un entier codé sur trois chiffres
- le millesime est un entier codé sur quatre chiffres

On souhaite donc que l'attribut n vin de vin m soit une chaine de caractères qui contient le millésime puis le numéro du vin. Par exemple, le tuple de la table vin : `(170, 'BOUZY', 1994, 'CHAMPAGNE', 15)` deviendra dans la table `vin_m` :`('1994170', 'BOUZY', 1994,'CHAMPAGNE', 15)`

```sql
CREATE OR REPLACE FUNCTION f_initialise_vin_m () RETURNS void AS $fun$
    DECLARE
        vins CURSOR FOR SELECT * FROM vin;
        new_vin_m TEXT;
    BEGIN
        RAISE NOTICE '*** Insertion dans vin_m ***';

        -- boucle sur le curseur
        FOR v IN vins LOOP
            -- création de la clé de vin_m
            new_vin_m := v.millesime::TEXT || v.n_vin::TEXT;
            -- affichage du tuple inséré (ça ne peut pas faire de mal)
            RAISE NOTICE '(%, %, %, %, %)',
                new_vin_m,
                v.cru,
                v.millesime,
                v.region,
                v.n_viticulteur;
            -- insertion du tuple dans vin_m
            INSERT INTO vin_m VALUES (
                new_vin_m,
                v.cru,
                v.millesime,
                v.region,
                v.n_viticulteur
            );
        END LOOP;

    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'Violation de clé primaire : le tuple existe déjà';
    END;
$fun$ LANGUAGE plpgsql;
```

#### 3. Créez un déclencheur qui, avant chaque insertion dans `vin_m`, vérifie si la valeur de millesime correspond bien au code entré dans `n_vin`. Si c’est le cas ou si millesime est NULL, on insère le tuple. Dans le cas contraire, on n'insère pas le tuple

```sql
CREATE OR REPLACE FUNCTION f_calcule_millesime () RETURNS TRIGGER AS
$fun$
    DECLARE
        extracted_millesime TEXT;
    BEGIN
        extracted_millesime := SUBSTRING(NEW.n_vin FROM 1 FOR 4);

        -- Si millesime est NULL on insère
        IF NEW.millesime IS NULL THEN
            NEW.millesime := CAST(extracted_millesime AS INTEGER);
            RETURN NEW;
        END IF;

        -- Si millesime n'est pas NULL, vérifier la correspondance
        IF NEW.millesime::TEXT = extracted_millesime THEN
            RETURN NEW;
        ELSE
            RAISE NOTICE 'Le millésime % ne correspond pas au code n_vin %', NEW.millesime, NEW.n_vin;
            RETURN NULL;
        END IF;
    END;
$fun$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS d_calcule_millesime ON vin_m;
CREATE TRIGGER d_calcule_millesime
BEFORE INSERT ON vin_m
FOR EACH ROW
EXECUTE PROCEDURE f_calcule_millesime();
```
