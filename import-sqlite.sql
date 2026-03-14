begin;

create table word_list (
  word text not null primary key
) without rowid;

create table agid_line (
  lid integer primary key,
  lemma text not null,
  pos text not null,
  pos_nis bool not null,
  line_confidence text not null,
  note text not null
);

create table agid_entry (
  eid integer primary key,
  lid integer not null,
  word text not null,
  form text not null,
  confidence text not null,
  word_nis bool not null,
  variant_level integer not null,
  variant_of integer
);

.mode tabs

.import 'wl.txt' word_list
.import 'agid_line.tab' agid_line
.import 'agid_entry.tab' agid_entry

commit;
