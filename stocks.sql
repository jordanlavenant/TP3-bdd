-- ###################################################################
-- # Application : PL/pgSQL script
-- # Fichier     : stock.sql
-- # Auteur      : BERRIRI
-- ###################################################################

-- ###################################################################
-- # Q1 : modification de la table vin
-- ###################################################################

ALTER TABLE vin 
    ADD COLUMN stock INTEGER DEFAULT 0 NOT NULL;

-- ###################################################################
-- # Q2 et Q3 : fonctions pour initialiser les stocks
-- ###################################################################

-- ***
-- *** f_initialise_stock_vin(num_vin, qte)
-- *** Permet d'initialiser le stock de vin à une quantité donnée via son ID
-- ***
CREATE OR REPLACE FUNCTION 
f_initialise_stock_vin(num_vin INTEGER, qte INTEGER) 
RETURNS void AS $fisv$
    BEGIN
        UPDATE vin
        SET stock = qte
        WHERE n_vin = num_vin;
    END;
$fisv$ LANGUAGE plpgsql;

-- ***
-- *** tests de la fonction f_initialise_stock_vin()
-- ***
SELECT f_initialise_stock_vin(170, 12);
SELECT f_initialise_stock_vin(170, -666);

-- ***
-- *** f_initialise_stock()
-- *** Permet d'initialiser le stock de l'intégralité des vins enregistrer dans la base de données
-- *** à une quantité de 24.
-- ***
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

-- ***
-- *** tests de la fonction f_initialise_stock_vin()
-- ***  
SELECT f_initialise_stock();

-- ###################################################################
-- # Q4 et Q5 : triggers 
-- ###################################################################

-- ***
-- *** f_verifie_stock() 
-- *** Vérifie avant insertion/mise à jour d'une commande que le stock de vin est suffisant
-- ***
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

-- ***
-- *** tests du trigger d_verifie_stock
-- ***
INSERT INTO commande(n_commande, n_buveur, n_vin, c_qte, c_date)
VALUES (99, 1100, 120, 25, '2025-12-23');

-- ***
-- *** f_diminue_stock()
-- *** Diminue le stock du vin commandé après insertion/mise à jour d'une commande
-- ***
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

-- ***
-- *** d_diminue_stock()
-- *** Déclencheur qui diminue automatiquement le stock après une commande validée
-- ***
DROP TRIGGER IF EXISTS d_diminue_stock ON commande;
CREATE TRIGGER d_diminue_stock 
AFTER INSERT OR UPDATE ON commande
FOR EACH ROW
EXECUTE PROCEDURE f_diminue_stock();

-- ***
-- *** tests du trigger d_diminue_stock
-- ***
INSERT INTO commande(n_commande, n_buveur, n_vin, c_qte, c_date)
VALUES (99, 1100, 180, 18, '2025-12-23');