-- ###################################################################
-- # Application : PL/pgSQL script
-- # Fichier     : millesime.sql
-- # Auteur      : BERRIRI 
-- ###################################################################

-- ###################################################################
-- # Q1 : table miroir
-- ###################################################################

-- ***
-- *** création de vin_m, une table miroir de vin
-- ***  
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


-- ###################################################################
-- # Q2 : fonction
-- ###################################################################

-- ***
-- *** f_initialise_vin_m() 
-- *** Intègre les valeurs de la table vin dans la table vin_m, avec la conversion du n_vin avec le millésime.
-- ***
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

-- ***
-- *** tests de la fonction f_initialise_vin_m()
-- ***
DELETE FROM vin_m;
SELECT f_initialise_vin_m();
SELECT f_initialise_vin_m(); -- pour tester l'exception


-- ###################################################################
-- # Q3 : déclencheur
-- ###################################################################

-- ***
-- *** f_calcule_millesime() 
-- *** Vérifie si la valeur de millesime correspond bien au code entré dans n_vin.
-- *** Si c’est le cas ou si millesime est NULL, on insère le tuple.
-- *** Dans le cas contraire, on n’insère pas le tuple.
-- ***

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

-- ***
-- tests du trigger d_calcule_millesime
-- ***
INSERT INTO vin_m
VALUES ('1988278', 'POMMARD', 1986, 'BOURGOGNE', 10);

INSERT INTO vin_m
VALUES ('1988278', 'POMMARD', NULL, 'BOURGOGNE', 10);

DELETE FROM vin_m;
SELECT f_initialise_vin_m();