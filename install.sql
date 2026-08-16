CREATE TABLE IF NOT EXISTS `ot_glovebox_locks` (
    `plate` varchar(16) NOT NULL,
    `owner_id` varchar(64) DEFAULT NULL,
    `salt` char(32) NOT NULL,
    `pin_hash` char(64) NOT NULL,
    `created_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`plate`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
