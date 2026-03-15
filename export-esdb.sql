-- prep

.bail on
PRAGMA foreign_keys = ON;
PRAGMA temp_store = MEMORY;

begin;

-- import from tsv

create temp table word_list (
  word text not null primary key
) without rowid;

create temp table infl_line (
  lid integer primary key,
  lemma text not null,
  base_pos text not null,
  pos_nis bool not null,
  line_confidence text not null,
  note text not null
);

create temp table infl_entry (
  eid integer primary key,
  lid integer not null,
  word text not null,
  pos text not null,
  confidence text not null,
  word_nis bool not null,
  variant_level integer not null,
  variant_of integer
);

.mode tabs

.import 'wl.txt' word_list
.import 'infl_line.tab' infl_line
.import 'infl_entry.tab' infl_entry

.mode column

update infl_line 
   set base_pos = 'm' 
 where base_pos = 'v' and pos_nis
   and (lemma,note) not in (select lemma,note from infl_line where base_pos = 'n');

-- remove existing data

delete from duplicate_derived;
delete from scowl_data;
delete from derived_variant_info;
delete from words;
delete from groups;

-- export to ESDB

insert into groups (group_id, base_pos, usage_note)
select lid, base_pos, note 
from infl_line;

insert into words (word_id, group_id, lemma_id, pos, word)
select lid, lid, lid, lemma_pos, lemma
from infl_line l join base_poses p using (base_pos);

insert into words (word_id, group_id, lemma_id, pos, word)
select eid, lid, lid, new_pos, word
from infl_entry as e 
join infl_line as l using (lid)
left join fix_pos p on l.base_pos = p.base_pos and e.pos = orig_pos;

insert into derived_variant_info (word_id, spelling, variant_level)
select eid,'_',variant_level 
  from infl_entry 
 where (lid,pos) in (select lid,pos from infl_entry where variant_level!= 0);

create temp table new_words as
select row_number() over (order by word) + (select max(word_id) from words) as word_id,
       word
  from word_list where word not in (select word from words);

insert into groups (group_id, base_pos)
select word_id, ''
  from new_words;

insert into words (word_id, group_id, lemma_id, pos, word)
select word_id, word_id, word_id, '?', word
  from new_words;

insert into scowl_data (size, group_id, pos)
select distinct 60, group_id, pos
from words;

-- clean up

create temp table dups as
select group_id, word, pos
  from duplicate_derived_view join words using (group_id, word) left join derived_variant_info using (word_id) 
  group by group_id, word, pos
 having min(coalesce(variant_level,0)) >= 5;

delete from derived_variant_info
where word_id in (select word_id from words join dups using (group_id, word));

delete from derived_variant_info 
 where word_id in (
   select word_id
     from words a
     join derived_variant_info as v using (word_id)
    where (group_id, pos) in (select group_id, pos from dups)
    group by group_id, pos
    having count(*) == 1 and count(*) filter (where variant_level = 0) == 1);

delete from words
 where (group_id, word) in (select group_id, word from dups);

-- finish

commit;
