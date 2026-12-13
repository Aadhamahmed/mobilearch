<script setup>
import { ARCHIVE_DEFAULT_DAYS } from '@/api/normalize';
import { fetchWaredArchiveDocuments } from '@/api/documents';
import DocumentsTable from '@/components/DocumentsTable.vue';
import DocumentViewerDialog from '@/components/DocumentViewerDialog.vue';
import { useDocuments } from '@/composables/useDocuments';

const { documents, loading, error, range, selected, load, open, close } =
  useDocuments(fetchWaredArchiveDocuments, { defaultDays: ARCHIVE_DEFAULT_DAYS });
</script>

<template>
  <div class="flex h-full min-h-0 flex-col">
    <DocumentsTable
      :documents="documents"
      :loading="loading"
      :error="error"
      :range="range"
      party-label="الجهة المرسلة"
      show-amanah-filter
      @refresh="load"
      @range-change="load"
      @open="open"
    />

    <DocumentViewerDialog
      inbox="wared"
      read-only
      :document="selected"
      @close="close"
    />
  </div>
</template>
