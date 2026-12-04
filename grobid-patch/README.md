# Patched GROBID sidecar: tables with a title but no legend

Since GROBID 0.8.2, `Table.isCompleteForTEI()` keeps a table only when it has both a header (the title, "Table 1.
Participants' characteristics") and a separate caption (a legend paragraph). A table with only a title is turned
back into body paragraphs, rows and all. Most PLOS tables, and many others, have only a title, so 0.9.1 dropped
most of them: on 26 PLOS ONE papers it kept 22 of 111 tables (0.8.1 kept 107).

`Table.java` here is GROBID 0.9.1's file (commit `523bb8e97f357e93682dc4eaa6d22faa8b5b93de`) with one change: a header
**or** a caption is enough, as in 0.8.1. The other checks in that method's callers stay, so text wrongly labelled as a
table still goes back to paragraphs. Measured on Modal with our request settings (oxjob #2876):

| | tables kept, 26 PLOS ONE papers (111 in the publisher's XML) | 149 random PDFs |
|---|---|---|
| stock 0.9.1 | 22 | 115 tables |
| patched 0.9.1 | 109 | 143 tables, no table lost, body text unchanged |

On the 149 random PDFs, all 30 tables the patch adds have a "Table N" title and rows; none rests on a legend alone.

`build.sh` built the image the deploy runs (once, not on every deploy): it reads GROBID's jars out of the stock image,
compiles `Table.java` against them for the Java version the stock classes target, swaps the classes into a copy of
`grobid-core-0.9.1.jar` and appends that jar as one layer on top of the stock image (`crane append`). It was pushed as
`grobid-api:grobid-0.9.1-full-tables-1`, started and run over the PDFs above before the workflow pinned its digest
(`GROBID_PATCHED_DIGEST` in `.github/workflows/aws.yml`).

```bash
# needs crane logged in to ECR, JDK 21, GNU tar (Linux)
grobid-patch/build.sh "grobid/grobid:0.9.1-full@sha256:35c83afedde0469ab7aef01870a26f6c402ae96cba535db5269f223fadc534ce" \
  <account>.dkr.ecr.us-east-1.amazonaws.com/grobid-api:grobid-0.9.1-full-tables-<n>
```

- **Roll back to stock GROBID:** set `GROBID_PATCHED_DIGEST: ""` in `.github/workflows/aws.yml` and push, or point the
  service at the previous task definition revision (no build).
- **Bumping GROBID:** replace `Table.java` with the new version's file plus this change (or drop the patch if upstream
  has fixed it), build a new tag and pin its digest; `build.sh` fails if the jar name or its Table classes differ.
