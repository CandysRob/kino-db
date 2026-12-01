-- Kinoprojekt: andmebaasi struktuur (MariaDB / MySQL)
-- Märkused:
--   * Vanuse asemel hoitakse sünnikuupäeva (users.birth_date).
--   * Raha on DECIMAL(8,2), mitte FLOAT, et vältida ümardusvigu.
--   * NULL lubatud väljad on teadlikud valikud – backend peab nendega arvestama
--     (nt broneeringul võib user_id puududa, kui ostab külaline).

create table users
(
    id            bigint unsigned auto_increment
        primary key,
    first_name    varchar(100)                                     not null,
    last_name     varchar(100)                                     not null,
    email         varchar(255)                                     not null,
    password_hash varchar(255)                                     not null,
    birth_date    date                                             null,
    phone         varchar(32)                                      null,
    role          enum ('customer', 'admin') default 'customer'    not null,
    created_at    datetime                   default current_timestamp() not null,
    updated_at    datetime                   default current_timestamp() not null on update current_timestamp(),
    constraint users_email_uindex
        unique (email)
);

create table genres
(
    id   int unsigned auto_increment
        primary key,
    name varchar(100) not null,
    constraint genres_name_uindex
        unique (name)
);

create table movies
(
    id               bigint unsigned auto_increment
        primary key,
    title            varchar(255)                                                          not null,
    original_title   varchar(255)                                                          null,
    description      text                                                                  null,
    duration_minutes smallint unsigned                                                     not null,
    release_date     date                                                                  null,
    age_rating       enum ('PERE', 'MS-6', 'MS-12', 'K-12', 'K-14', 'K-16', 'K-18') default 'PERE' not null,
    language         varchar(50)                                                           null,
    poster_url       varchar(2048)                                                         null,
    trailer_url      varchar(2048)                                                         null,
    created_at       datetime default current_timestamp()                                  not null,
    constraint movies_duration_check
        check (duration_minutes > 0)
);

create table movie_genres
(
    movie_id bigint unsigned not null,
    genre_id int unsigned    not null,
    primary key (movie_id, genre_id),
    constraint movie_genres_movies_id_fk
        foreign key (movie_id) references movies (id)
            on delete cascade,
    constraint movie_genres_genres_id_fk
        foreign key (genre_id) references genres (id)
            on delete cascade
);

create table people
(
    id         bigint unsigned auto_increment
        primary key,
    first_name varchar(100) not null,
    last_name  varchar(100) not null,
    birth_date date         null
);

create table movie_people
(
    movie_id       bigint unsigned               not null,
    person_id      bigint unsigned               not null,
    role           enum ('director', 'actor')    not null,
    character_name varchar(255)                  null,
    primary key (movie_id, person_id, role),
    constraint movie_people_movies_id_fk
        foreign key (movie_id) references movies (id)
            on delete cascade,
    constraint movie_people_people_id_fk
        foreign key (person_id) references people (id)
            on delete cascade
);

create table halls
(
    id          int unsigned auto_increment
        primary key,
    name        varchar(100) not null,
    description text         null,
    constraint halls_name_uindex
        unique (name)
);

create table seats
(
    id          bigint unsigned auto_increment
        primary key,
    hall_id     int unsigned                                       not null,
    seat_row    smallint unsigned                                  not null,
    seat_number smallint unsigned                                  not null,
    seat_type   enum ('regular', 'vip', 'wheelchair') default 'regular' not null,
    constraint seats_hall_row_seat_uindex
        unique (hall_id, seat_row, seat_number),
    constraint seats_halls_id_fk
        foreign key (hall_id) references halls (id)
            on delete cascade
);

create table screenings
(
    id         bigint unsigned auto_increment
        primary key,
    movie_id   bigint unsigned                       not null,
    hall_id    int unsigned                          not null,
    starts_at  datetime                              not null,
    format     enum ('2D', '3D', 'IMAX') default '2D' not null,
    language   varchar(50)                           null,
    subtitles  varchar(50)                           null,
    base_price decimal(8, 2)                         not null,
    constraint screenings_movies_id_fk
        foreign key (movie_id) references movies (id),
    constraint screenings_halls_id_fk
        foreign key (hall_id) references halls (id),
    constraint screenings_price_check
        check (base_price >= 0)
);

create index screenings_hall_starts_at_index
    on screenings (hall_id, starts_at);

create index screenings_starts_at_index
    on screenings (starts_at);

create table ticket_types
(
    id               int unsigned auto_increment
        primary key,
    name             varchar(50)                 not null,
    discount_percent tinyint unsigned default 0  not null,
    constraint ticket_types_name_uindex
        unique (name),
    constraint ticket_types_discount_check
        check (discount_percent <= 100)
);

create table bookings
(
    id             bigint unsigned auto_increment
        primary key,
    user_id        bigint unsigned                                              null,
    customer_email varchar(255)                                                 not null,
    status         enum ('pending', 'paid', 'cancelled', 'refunded') default 'pending' not null,
    total_price    decimal(8, 2)                                                not null,
    created_at     datetime default current_timestamp()                         not null,
    paid_at        datetime                                                     null,
    constraint bookings_users_id_fk
        foreign key (user_id) references users (id)
            on delete set null,
    constraint bookings_total_price_check
        check (total_price >= 0)
);

-- Üks rida = üks istekoht ühel seansil.
-- unique (screening_id, seat_id) välistab sama koha topeltmüügi.
-- Broneeringu tühistamisel tuleb tema piletid kustutada, et koht vabaneks.
-- NB: andmebaas ei kontrolli, et seat_id kuulub seansi saali – seda teeb backend.
create table tickets
(
    id             bigint unsigned auto_increment
        primary key,
    booking_id     bigint unsigned not null,
    screening_id   bigint unsigned not null,
    seat_id        bigint unsigned not null,
    ticket_type_id int unsigned    not null,
    price          decimal(8, 2)   not null,
    constraint tickets_screening_seat_uindex
        unique (screening_id, seat_id),
    constraint tickets_bookings_id_fk
        foreign key (booking_id) references bookings (id)
            on delete cascade,
    constraint tickets_screenings_id_fk
        foreign key (screening_id) references screenings (id),
    constraint tickets_seats_id_fk
        foreign key (seat_id) references seats (id),
    constraint tickets_ticket_types_id_fk
        foreign key (ticket_type_id) references ticket_types (id),
    constraint tickets_price_check
        check (price >= 0)
);

create table reviews
(
    id         bigint unsigned auto_increment
        primary key,
    user_id    bigint unsigned                      not null,
    movie_id   bigint unsigned                      not null,
    rating     tinyint unsigned                     not null,
    body       text                                 null,
    created_at datetime default current_timestamp() not null,
    constraint reviews_user_movie_uindex
        unique (user_id, movie_id),
    constraint reviews_users_id_fk
        foreign key (user_id) references users (id)
            on delete cascade,
    constraint reviews_movies_id_fk
        foreign key (movie_id) references movies (id)
            on delete cascade,
    constraint reviews_rating_check
        check (rating between 1 and 5)
);

-- published_at = null tähendab mustandit.
create table news
(
    id           bigint unsigned auto_increment
        primary key,
    author_id    bigint unsigned                      null,
    title        varchar(255)                         not null,
    slug         varchar(255)                         not null,
    body         text                                 not null,
    image_url    varchar(2048)                        null,
    published_at datetime                             null,
    created_at   datetime default current_timestamp() not null,
    updated_at   datetime default current_timestamp() not null on update current_timestamp(),
    constraint news_slug_uindex
        unique (slug),
    constraint news_users_id_fk
        foreign key (author_id) references users (id)
            on delete set null
);
