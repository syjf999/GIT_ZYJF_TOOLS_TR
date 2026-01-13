*FUNCTION-POOL strd MESSAGE-ID tk.

INCLUDE: ctsproject.

TYPE-POOLS: sabc,
            sctsa,
            sctsc,
            trnsp,
            trsel,
            trwbo,
            strwb,
            strhi.

TABLES: dd02l,                         " table of tables
        dd25l,                         " table of views
        ko007,                         " screen TRINT_TADIR_POPUP
        ko008,                         " screen TR_ORDER_CHOICE
        ko018,                         " call TR_SHOW_OBJECT_ATTRIBUTES
        ko026,                         " screen trint_popup_edit_cancel
        objh,                          " object definition headers
        tdkz,                          " exception table reserved names
        tfdir,                         " function directory
        tlock,                         " lock entries
        umodobj.                       " SPAU Ableichstabelle

TYPES: tt_enqueue     LIKE      rse_tlock   OCCURS 0.


************************************************************************
*** Field Symbols                                                    ***
************************************************************************
FIELD-SYMBOLS: <objname>,              "eigener Objektname
               <parents>.              "Eltern-Objektname

************************************************************************
*** Internal Fields                                                  ***
************************************************************************
CONSTANTS: k_a(1)          TYPE c VALUE 'A',
           k_f(1)          TYPE c VALUE 'F',
           k_k(1)          TYPE c VALUE 'K',
           k_l(1)          TYPE c VALUE 'L',
           k_n(1)          TYPE c VALUE 'N',
           k_p(1)          TYPE c VALUE 'P',
           k_x(1)          TYPE c VALUE 'X',

           gc_genflag_values(4) TYPE c VALUE ' XT'.
* Constants for control parameters of system behavior
CONSTANTS: gc_old_oci_name(32) type c value 'USE_OCI_700_SP12',
           gc_old_oci_value(32) type c value 'ACTIVE_01'.

DATA:   w_exception(30)           TYPE c,
*** only for TRINT_TADIR_POPUP *****************************************
        w_no_tadir(1)             TYPE c,
        gv_non_original(1)        TYPE c,
        w_read_only(1)            TYPE c,
        w_masterflag              LIKE    trpari-s_checked,
        w_answer(1)               TYPE c,
        w_delete_tadir(1)         TYPE c,
        gv_wbo_internal           LIKE    trpari-s_checked,
        gv_object_transport       LIKE    trpari-s_checked,
        gv_edit_task              LIKE    e070-trkorr,
        gv_name_too_long_for_old  LIKE    trpari-s_checked,
        gv_devtype                LIKE    tcesyst-devtype,
        gv_funcname               LIKE    rs38l-name,
        gv_action(10)             TYPE    c,
        gv_only_recip             TYPE    c,
        gv_tadir_pbo_dont_save    TYPE    c,
        gs_tadir_pbo_in           LIKE    tadir,
        gv_suppress_mod_show      LIKE    trpari-flag,
        gv_show_only_check_like_ins LIKE  trpari-flag,
        okcode                    LIKE    sy-ucomm,
        gv_project_check          LIKE    trpari-flag,
        gr_badi_screen            TYPE REF TO cl_badi_base,
        gv_badi_dynnr             TYPE    scradnum,
        gv_badi_prog              TYPE    program.

************************************************************************
*** Internal structures                                              ***
************************************************************************
DATA: w_e071    LIKE  e071.
DATA: w_objh    LIKE  objh.

DATA: BEGIN OF t_lpart OCCURS 10,
         part(80)       TYPE c,
         len            LIKE   tlock-len,
      END OF t_lpart.

DATA: BEGIN OF gt_cua_tab OCCURS 1,
          function LIKE sy-ucomm,
        END OF gt_cua_tab.

*** only for TR_TYPE_CHECK  ********************************************
DATA: BEGIN OF tr_lpart OCCURS 10,
         part(80)      TYPE c,
         len            LIKE   tlock-len,
      END OF tr_lpart.

*** only for TRINT_CHECK_COMM_KEYSYNTAX ********************************
DATA: gv_e071k_obj_name         LIKE   dntab-tabname,
      w_objname1        LIKE   dntab-tabname,
      gv_e071k_mastername      LIKE   e071k-mastername.
DATA: gt_nametab_of_tabu TYPE TABLE OF dntab.

*** only for TRINT_TADIR_POPUP *****************************************
DATA: gt_tdevc   LIKE  tdevc.
DATA: BEGIN OF t_excl OCCURS 10,       "excluded functioncodes
         fcode(4)       TYPE c,
      END OF t_excl.
DATA: gt_e071 LIKE e071 OCCURS 0 WITH HEADER LINE.


TYPES: BEGIN OF ty_err,
       pgmid    LIKE tadir-pgmid,
       object   LIKE tadir-object,
       obj_name LIKE tadir-obj_name,
       devclass LIKE tadir-devclass,
       msgid    LIKE sy-msgid,
       msgno    LIKE sy-msgno,
       sent     LIKE trpari-flag,
       END OF ty_err.

TYPES: ty_errs TYPE SORTED TABLE OF ty_err
               WITH UNIQUE KEY pgmid object obj_name msgid msgno.

TYPES:BEGIN OF ty_err_cond,
        msgid    LIKE sy-msgid,
        msgno    LIKE sy-msgno,
        END OF ty_err_cond.

TYPES:ty_errs_cond TYPE SORTED TABLE OF ty_err_cond
      WITH UNIQUE KEY  msgid msgno.


***structure with info for calling raise_err-routines

TYPES: BEGIN OF ty_ec_raise_err_info,
tabix          TYPE sy-tabix,
dialog         TYPE c,
send_message   TYPE c,
no_show_option TYPE c.
TYPES: END OF ty_ec_raise_err_info.

****tables with objects

TYPES: ty_ko200s TYPE STANDARD TABLE OF ko200 WITH DEFAULT KEY,
       ty_e071ks TYPE STANDARD TABLE OF e071k WITH DEFAULT KEY.

***tlock with additional ordernumber (lockholding order when task)
TYPES: BEGIN OF ty_obj_lck_order.
INCLUDE  STRUCTURE tlock.
TYPES: orderno  TYPE      trkorr,
       END OF ty_obj_lck_order.

TYPES: ty_obj_lck_orders TYPE STANDARD TABLE OF ty_obj_lck_order
                                       WITH DEFAULT KEY.


DATA: gv_ps_asked_ec(1)           TYPE  c,
      gv_reci_mess_sent(1)        TYPE  c,
      gv_cico_mess_sent(1)        TYPE  c.


* RAISE EXCEPTION of type show only
DATA: gc_raise1_central_basis(2)         TYPE  c  VALUE '01',
      gc_raise1_closed_ale_object(2)     TYPE  c  VALUE '02',
      gc_raise1_closed_client(2)         TYPE  c  VALUE '03',
      gc_raise1_closed_system(2)         TYPE  c  VALUE '04',
      gc_raise1_ddic_in_customer_sys(2)  TYPE  c  VALUE '05',
      gc_raise1_different_ordertypes(2)  TYPE  c  VALUE '06',
      gc_raise1_different_tasktypes(2)   TYPE  c  VALUE '07',
      gc_raise1_enqueue_failed(2)        TYPE  c  VALUE '08',
      gc_raise1_generated_object(2)      TYPE  c  VALUE '09',
      gc_raise1_ill_lock(2)              TYPE  c  VALUE '10',
      gc_raise1_lock_enqueue_failed(2)   TYPE  c  VALUE '11',
      gc_raise1_mixed_orders(2)          TYPE  c  VALUE '12',
      gc_raise1_mix_local_transp_obj(2)  TYPE  c  VALUE '13',
      gc_raise1_no_license(2)            TYPE  c  VALUE '14',
      gc_raise1_no_repair_system(2)      TYPE  c  VALUE '15',
      gc_raise1_no_shared_repair(2)      TYPE  c  VALUE '16',
      gc_raise1_object_locked(2)         TYPE  c  VALUE '17',
      gc_raise1_object_not_patchable(2)  TYPE  c  VALUE '18',
      gc_raise1_repaired_object(2)       TYPE  c  VALUE '19',
      gc_raise1_show_client(2)           TYPE  c  VALUE '20',
      gc_raise1_unallowed_superuser(2)   TYPE  c  VALUE '21',
      gc_raise1_unknown_devclass(2)      TYPE  c  VALUE '22',
      gc_raise1_tadir_missing(2)         TYPE  c  VALUE '39',
      gc_raise1_custom_obj_at_sap(2)     TYPE  c  VALUE '40',

* RAISE EXCEPTION of type cancel edit
      gc_raise2_but_se01(2)              TYPE  c  VALUE '23',
      gc_raise2_category_mixture(2)      TYPE  c  VALUE '24',
      gc_raise2_custom_obj_at_sap(2)     TYPE  c  VALUE '25',
      gc_raise2_no_check_call(2)         TYPE  c  VALUE '26',
      gc_raise2_no_header_object(2)      TYPE  c  VALUE '27',
      gc_raise2_no_order_selected(2)     TYPE  c  VALUE '28',
      gc_raise2_system_error(2)          TYPE  c  VALUE '29',
      gc_raise2_unknown_objecttype(2)    TYPE  c  VALUE '30',
      gc_raise2_append_error_keys(2)     TYPE  c  VALUE '31',
      gc_raise2_append_error_objct(2)    TYPE  c  VALUE '32',
      gc_raise2_append_error_order(2)    TYPE  c  VALUE '33',
      gc_raise2_repaired_object(2)       TYPE  c  VALUE '34',
      gc_raise2_tadir_missing(2)         TYPE  c  VALUE '35',
      gc_raise2_tadir_update_error(2)    TYPE  c  VALUE '36',
      gc_raise2_unknown_devclass(2)      TYPE  c  VALUE '37',
      gc_raise2_access_denied(2)         TYPE  c  VALUE '38',
      gc_raise2_closed_system(2)         TYPE  c  VALUE '41',
      gc_raise2_change_manager_lock(2)   TYPE  c  VALUE '42'.


***values for dynpro-numbers                       *********************
* Changed from LIKE FELD-DYNNR to TYPE SCRFDYNNR according to
*  IM 0120061532 0004478696 2001
DATA: gc_dynnr_350  TYPE scrfdynnr VALUE '350',
      gc_dynnr_351  TYPE scrfdynnr VALUE '351',
      gc_dynnr_352  TYPE scrfdynnr VALUE '352',
      gc_dynnr_353  TYPE scrfdynnr VALUE '353',
      gc_dynnr_354  TYPE scrfdynnr VALUE '354'.



************************************************************************
*** only for TRINT_POPUP_EDIT_CANCEL_O_SHOW ****************************
DATA: gt_cua_0350_excl LIKE vimexclfun OCCURS 5 WITH HEADER LINE,
      gt_0350_e071     TYPE e071       OCCURS 5 WITH HEADER LINE,
      gt_0350_e071k    TYPE e071k      OCCURS 5 WITH HEADER LINE.
DATA: BEGIN OF gt_text_0350  OCCURS 10,
        TEXT  LIKE  ko026-text55,
      END OF gt_text_0350.
DATA: gv_text_0350_length   TYPE  i,
      gv_0350_cursor        LIKE  sy-index,
      gv_0350_function      LIKE  ko026-funcpop,
      gv_0350_lock_tabix    LIKE  sy-tabix,
      gv_0350_msgid         LIKE  sy-msgid,
      gv_0350_msgno         LIKE  sy-msgno,
      gv_0350_msgv1         LIKE  sy-msgv1,
      gv_0350_msgv2         LIKE  sy-msgv2,
      gv_0350_msgv3         LIKE  sy-msgv3,
      gv_0350_msgv4         LIKE  sy-msgv4,
      gv_0350_obj_tabix     LIKE  sy-tabix.

*** TRINT_OBJECTS_CHECK_AND_INSERT
* type for message
TYPES: BEGIN OF gty_message,
         id TYPE symsgid,
         ty TYPE symsgty,
         no TYPE symsgno,
         v1 TYPE symsgv,
         v2 TYPE symsgv,
         v3 TYPE symsgv,
         v4 TYPE symsgv,
       END OF gty_message.

* type for error with message
TYPES: BEGIN OF gty_error_with_message,
         error TYPE trboolean.                  " an error occured
INCLUDE TYPE gty_message.                       " message for the error
TYPES: END OF gty_error_with_message.

* type for invocations of TRINT_TADIR_INTERFACE
TYPES: BEGIN OF gty_extended_tadir.
INCLUDE TYPE tadir.
TYPES:   rep_set TYPE trboolean,                " set repair flag
         rep_remv TYPE trboolean,               " remove repair flag
         gen_set TYPE trboolean,                " set generation flag
         gen_remv TYPE trboolean,               " remove generation flag
         wbo_internal TYPE trboolean,           " indicator for WBO internal call: allows creation of TADIR entry with values read from GTADIR
         ins_mode TYPE trboolean,               " indicator for creation of new TADIR entry
       END OF gty_extended_tadir.

* structured type for special error causes of syntactical check (TR_CHECK_TYPE)
TYPES: BEGIN OF gty_check_error,
         no_object_name TYPE trboolean,         " missing object name
         name_too_long TYPE trboolean,          " object name too long
         nonstandard_chars TYPE trboolean,      " object name contains characters, which do not belong to the syntactical character set
                                                " this is an error only, if the object type does not allow such characters
         r3trtext_syntaxerror TYPE trboolean,   " syntactical incorrect object name for R3TR TEXT
       END OF gty_check_error.

* control panel type for handling project system
TYPES: BEGIN OF gty_project_handling,
         no_ps TYPE trboolean,                  " no invocation out of context of project system
         project TYPE trkorr_p,                 " id of CTS project
         no_request_locks TYPE trboolean,       " no locks on request/task level currently do exist
         err_msg TYPE gty_error_with_message,   " error in project system (e.g. project is closed)
       END OF gty_project_handling.

* control panel type for handling object recording
TYPES: BEGIN OF gty_recording,
         db_changes TYPE trboolean,             " DB changes were already made ==> rollback in case of subsequent errors
         request TYPE trkorr,                   " request used for recording
         request_owner TYPE tr_as4user,         " owner of request used for recording
         request_enqueued TYPE trboolean,       " request is enqueued
* task info in case, mixture of originals/non-originals is not supported (classical invocation)
         no_mix_task TYPE trkorr,               " task of current user used for recording
         no_mix_task_type TYPE trfunction,      " type of task used for recording
* task info in case, mixture of originals/non-originals is supported (remote WBO API invocation)
         task TYPE trkorr,                      " correction or customizing task used for recording
         repair TYPE trkorr,                    " repair task used for recording
* additional control parameters
         user_participates TYPE trboolean,      " does the current user participate in the request (any task type or status; former lq_task_found)
         use_foreign_request TYPE trboolean,    " use the request for recording even if the current user does not yet participate (former lv_create_new_task)
         task_creation_possible TYPE trboolean, " creation of a new task in the request is possible (authorization, request status; former lv_create_allowed)
* info for error messages
         e071_tabix TYPE sytabix,               " index reference for locked object on table entry e071/ko200
         request_obj_text TYPE symsgv,          " textual representation of key of object locked in the request
         task_obj_text TYPE symsgv,             " textual representation of key of object locked in the task
         request_owner_text TYPE symsgv,        " textual representation of the request and its owner
         task_owner_text TYPE symsgv,           " textual representation of the task and its owner
       END OF gty_recording.

* info type on object "shared" (simultanously changed) with some other user
TYPES: BEGIN OF gty_share_info,
         obj_name TYPE trobj_name,              " name of shared object
         trkorr TYPE trkorr,                    " request/task holding the current lock
         as4user TYPE tr_as4user,               " name of other user sharing the object
       END OF gty_share_info.

* control panel type for handling dialogs for single objects (only relevant for invocations with dialog)
TYPES: BEGIN OF gty_s_dialog_handling,
         send_devclass_message TYPE trboolean,  " send a message on missing package in TADIR popup
         show_only_check_like_ins TYPE trboolean," display mode in TADIR popup even in insert case
         suppress_mod_show TYPE trboolean,      " do not offer toggle display/change in TADIR popup
       END OF gty_s_dialog_handling.

* control panel type for handling dialogs for all objects (only relevant for invocations with dialog)
TYPES: BEGIN OF gty_m_dialog_handling,
         dark_set_devclass TYPE devclass,       " package from context (SE80) which is used for new objects without TADIR popup
         is_request_set_dark TYPE trboolean,    " is the standard request used for recording without request popup
         display_button TYPE trboolean,         " offer display button in TRINT_ORDER_CHOICE
         point_out_non_default_target TYPE trboolean," send popup in TRINT_ORDER_CHOICE if request with non default target is choosen
         share TYPE gty_share_info,             " previously found object share for info messages
       END OF gty_m_dialog_handling.

* control panel types for managing flags and attributes
* 1) object independent flags and attributes
TYPES: BEGIN OF gty_global_panel,
         masterflag TYPE trboolean,             " invocation by user DDIC
         dialog TYPE trboolean,                 " sending SAPgui dialogs is allowed
         suppress_dialog TYPE trboolean,        " do not send any SAPgui dialog (inverse of previous field)
         checkin_external TYPE trboolean,       " invocation for checkin of externally edited objects
         sfw_bcset_rec TYPE ccorigcont,         " Switch framework: BC-Set recording is activated in current client
         append_to_foreign_request TYPE trboolean," in case of recording on request level: allow foreign requests
         append_to_request_with_lock TYPE trboolean," in case of recording on request level: lock object
         attribute_keys TYPE cts_req_attr_keys, " request attribute keys for request selection
         attributes TYPE scts_attrs,            " request attributes for request creation
         req_workbench_create TYPE trboolean,   " current user is authorized to create workbench requests
         req_customizing_create TYPE trboolean, " current user is authorized to create customizing requests
         task_correction_create TYPE trboolean, " current user is authorized to create correction tasks
         task_repair_create TYPE trboolean,     " current user is authorized to create repair tasks
         task_customizing_create TYPE trboolean," current user is authorized to create customizing tasks
         cwb_is_active TYPE trboolean,          " transport interface was called by tx SCWB: suppress popups
       END OF gty_global_panel.

* 2) flags and attributes of one object
TYPES: BEGIN OF gty_single_panel,
         e071_tabix TYPE sytabix,               " index reference on table entry e071/ko200
         ko200 TYPE ko200,                      " copy of corresponding entry of table ct_ko200 (for changes which must not be reflected in ct_ko200)
         obj_text TYPE symsgv,                  " textual representation of object key
         tadir_text TYPE symsgv,                " textual representation of TADIR key, or space, if no TADIR entry is required
         check_result TYPE c LENGTH 1,          " result from syntantical check: SPACE, S, R, T, L, P
         check_error TYPE gty_check_error,      " special error causes of syntactical check
         lock_key TYPE tlock_int,               " lock key for CTS object locks
         tadir TYPE tadir,                      " object's catalog entry, if object requires a catalog entry
         gtadir TYPE gtadir,                    " object's global catalog entry. Only filled, if tadir_exists = space.
         tdevc TYPE tdevc,                      " TDEVC entry of object's package
         namespace TYPE namespace,              " namespace
         category TYPE trcateg,                 " object category
         cli_dep TYPE trboolean,                " object is client dependent
         curr_setting TYPE cursetting,          " object is changeable in productive clients (current setting)
         table_type TYPE tabclass,              " table type of a table entry object (inttab,pool,cluster,transp,view..)
         table_contflag TYPE contflag,          " table delivery class of a table entry object (C, E, S,..)
         language_dep TYPE trlangtyp,           " language dependency of object (text only, no text, mixed)
         language_type TYPE trlangtypa,         " type of current language for translation relevant parts of object (master, 1st, 2nd)
         logo_object TYPE trboolean,            " object type defined in SOBJ or TABU object
         complete_only TYPE trboolean,          " object can be recorded as complete tadir object only
         dsys_note_exception TYPE trboolean,    " SAP documentation objects, which are changeable at special client settings
         name_too_long_for_old TYPE trboolean,  " object name too long for releases < 4.0 (no transport possible into releases < 4.0)
* Flag no_wbo_control is set for new TADIR objects during classical check invocation for
* historical reasons. This influences export parameter WE_OBJECTS_APPENDABLE.
* Behavior must not be changed for compatibility reasons.
* In case of remote WBO API invocation no_wbo_control is set for new TADIR objects only,
* if the package is specified and does not have change recording.
         no_wbo_control TYPE trboolean,         " no change recording (former lq_exit)
         tadir_exists TYPE trboolean,           " TADIR entry exists and shall not be ignored by ko200
         tadir_operation TYPE c LENGTH 1,       " TADIR operation mode (M,I) derived from tadir_exists (former lv_mode)
         unknown_tadir TYPE trboolean,          " TADIR entry does not exist and is not specified in ko200 (former lv_no_tadir)
         internal_tadir_handling TYPE trboolean," Invoke TADIR interfaces in WBO internal mode
         use_gtadir TYPE trboolean,             " Use values from GTADIR for TADIR entry creation
         no_tdevc TYPE trboolean,               " TDEVC entry is missing for object's package (not filled for R3TR DEVC objects during package creation)
         missing_devclass TYPE devclass,        " name of R3TR DEVC object, which is missing in TDEVC (only relevant for package creation)
         has_local_devclass TYPE trboolean,     " object has devclass without change recording
         central_basis TYPE trboolean,          " object belongs to upgrade critical system functionality
         check_license TYPE trboolean,          " object requires license check for modification
         only_user_license TYPE trboolean,      " object requires only user license check for modification
         task_type TYPE trfunction,             " task type for recording
         request_type TYPE trfunction,          " request type for recording
         tarsystem TYPE tr_target,              " target system of requests for recording
         locked TYPE trboolean,                 " object is currently locked for some request/task
         no_proper_lock TYPE trboolean,         " object is not properly locked -> append is needed
         diag TYPE gty_s_dialog_handling,       " dialog control parameters (only relevant for invocations with dialog)
* fields describing special errors
         error_tresn TYPE gty_error_with_message," error/warning because of TRESN conflict
         repoid TYPE scts_abap_vcs_repository_id," ID of the target repository
       END OF gty_single_panel.

* 3) flags and attributes cumulated for all objects
TYPES: BEGIN OF gty_multi_panel,
         category TYPE trcateg,                 " cumulated object category (SYST wins)
         cli_dep TYPE trboolean,                " at least one object is client dependent
* Flags no_wbo_control and wbo_control are only set, if info on change recording is complete.
* I.e. the flags are not set by a new TADIR object, if it is still unknown, whether the
* object will be created in a package with or without change recording.
         no_wbo_control TYPE trboolean,         " at least one object without change recording
         wbo_control TYPE trboolean,            " at least one object with change recording (former lq_append)
         unknown_tadir TYPE trboolean,          " for at least one object TADIR entry does not exist and is not specified in ko200
         request_type TYPE trfunction,          " cumulated request type for recording
         tarsystem TYPE tr_target,              " cumulated target system of requests for recording
         append_needed TYPE trboolean,          " at least one object to be recorded in request/task (object with change recording, which is not yet locked)
                                                " or one object requiring creation of a TADIR entry with still unknown package (check invocation of remote WNO API only)
* required tasks in case, mixture of originals/non-originals is not supported (classical invocation)
         no_mix_task_type TYPE trfunction,      " cumulated task type for recording in case, mixture of originals/non-originals is not supported
* required tasks in case, mixture of originals/non-originals is supported (remote WBO API invocation)
         task_append_needed TYPE trboolean,     " at least one object to be recorded in correction or customizing task
                                                " or one original object requiring creation of a TADIR entry with still unknown package (check invocation only)
         repair_append_needed TYPE trboolean,   " at least one object to be recorded in repair task
                                                " or one non-original object requiring creation of a TADIR entry with still unknown package (check invocation only)
         task_types_determined TYPE trboolean,  " info on required tasks is complete
         create_objects TYPE trboolean,         " at least one object to be newly created
         append_obj_text TYPE symsgv,           " textual representation of object with change recording
         local_obj_text TYPE symsgv,            " textual representation of object without change recording
         local_obj_devclass TYPE devclass,      " package name of object without recording, or SPACE if this object does not require an tadir entry
         correction_obj_text TYPE symsgv,       " textual representation of object requiring correction or customizing task
         repair_obj_text TYPE symsgv,           " textual representation of object requiring repair task
         target_obj_text TYPE symsgv,           " textual representation of object requiring a specific transport target
         recording TYPE gty_recording,          " control parameters for object recording
         diag TYPE gty_m_dialog_handling,       " dialog control parameters (only relevant for invocations with dialog)
* fields describing special errors
         error_tadir TYPE gty_error_with_message," error on an object catalog entry
         error_devclass TYPE gty_error_with_message," error on a package
* process control flags and attributes depending on cumulated object attributes
         log_master_changes TYPE trboolean,     " log changes by user DDIC (only at SAP, former lq_user_log)
         lockable_only TYPE trboolean,          " Switch framework: only lockable objects, no customizing objects
         cli_dep_only TYPE trboolean,           " Switch framework: only client dependent customizing objects
         call_scpr_transport TYPE trboolean,    " Switch framework: invoke recording of switch objects
         ps TYPE gty_project_handling,          " CTS project system control handle
         repoid TYPE scts_abap_vcs_repository_id," ID of the target repository
       END OF gty_multi_panel.

* 4) flags and attributes stored in memory
TYPES: BEGIN OF gty_memory_object,
         e071_pgmid TYPE pgmid,                 " key of object for recording
         e071_object TYPE trobjtype,            " key of object for recording
         e071_obj_name TYPE trobj_name,         " key of object for recording
         e071_gennum TYPE trgennum,             " language info of object for recording
         e071_objfunc TYPE objfunc,             " recording function of object for recording
         check_result TYPE c LENGTH 1.          " result from syntantical check: SPACE, S, R, T, L, P
INCLUDE  TYPE gty_check_error.                  " special error causes of syntactical check
TYPES:   namespace TYPE namespace,              " namespace
         category TYPE trcateg,                 " object category
         cli_dep TYPE trboolean,                " object is client dependent
         curr_setting TYPE cursetting,          " object is changeable in productive clients (current setting)
         table_type TYPE tabclass,              " table type of a table entry object (inttab,pool,cluster,transp,view..)
         table_contflag TYPE contflag,          " table delivery class of a table entry object (C, E, S,..)
         language_dep TYPE trlangtyp,           " language dependency of object (text only, no text, mixed)
         language_type TYPE trlangtypa,         " type of current language for translation relevant parts of object (master, 1st, 2nd)
         logo_object TYPE trboolean,            " object type defined in SOBJ or TABU object
         complete_only TYPE trboolean,          " object can be recorded as complete tadir object only
         name_too_long_for_old TYPE trboolean,  " object name too long for releases < 4.0 (no transport possible into releases < 4.0)
         no_wbo_control TYPE trboolean.         " no change recording (former exit)
INCLUDE  TYPE tadir.                            " object catalog entry
INCLUDE  TYPE tlock_int.                        " lock key for CTS object locks
TYPES: END OF gty_memory_object.
TYPES: gty_memory_objects TYPE STANDARD TABLE OF gty_memory_object WITH NON-UNIQUE DEFAULT KEY.

* SFW: global flag preventing recursive calls of Switch-BC-Set recording
DATA:  gv_scpr_transport_called(1) TYPE c,
* List of message already confirmed in popup dialog with "Yes to all" - note 1609940
       gt_confirmed_messages       TYPE TABLE OF gty_message.

*** TRINT_ORDER_CHOICE
DATA:   gv_first_toc           TYPE c,
        ko008_trkorr_old       LIKE e070-trkorr,
        w_trkorr               LIKE e070-trkorr,
        w_order                LIKE e070-trkorr,
        w_simulation           LIKE trpari-w_simulat,
        gv_append_to_fo        TYPE c,
        gv_append_to_order     TYPE c,
        gv_current_project     TYPE trkorr_p,
        gv_current_repo        TYPE e070c-repoid,
        gv_warn_nostand_tar    LIKE trpari-s_checked,
        w_client               LIKE e070c-client,
        gv_tarsystem           LIKE e070-tarsystem,
        w_suppress_dialog      LIKE ko008-dial_flag,
        w_cli_dep              LIKE trpari-w_cli_dep,
        w_remove_locks         LIKE trpari-s_checked,
        gv_with_display_icon   LIKE trpari-s_checked,
        gv_with_attribute_icon TYPE c,
        dv_302_text(120)       TYPE c,
        w_next_action     LIKE sy-ucomm. "navigation function <-> dynpro

DATA:   gs_e070          LIKE e070 .   " for input of E070
DATA:   gt_e071_for_302  TYPE tr_objects.

DATA:   w_order_type     TYPE e070-trfunction,
        w_task_type      TYPE e070-trfunction,
        w_task_type_set  LIKE trpari-w_longstat.

* Dynpro dummies
DATA:   fill_space(1).

************************************************************************
*--constants and data for creating requests
CONSTANTS: gc_digits(10)       TYPE c VALUE '0123456789',
           gc_e070l_key_low    TYPE e070l-lastnum   VALUE 'TRKORR',
           gc_e070l_key_high   TYPE e070l-lastnum   VALUE 'TRKORR_HI'.
DATA:      gv_valid_tokens(36) TYPE c,
           gv_first            TYPE c,
           gv_last             TYPE c.

*** constant lengths of transporttypes ********************************
INCLUDE ttypleng.
*** Constant values Data Dictionary
INCLUDE rddinkon.
*** Constant values Modification system
INCLUDE rddkorri.
*  constants for development class maintenance and access
INCLUDE rdddevcc.
*** Constant values global tadir access
INCLUDE sditcons.
****Constants controling changeability of delivery-units
INCLUDE rsctsdlvu.

************************************************************************
*  M A K R O S
************************************************************************
DEFINE current_message_raising.
  message id     sy-msgid
          type   sy-msgty
          number sy-msgno
          with   sy-msgv1 sy-msgv2 sy-msgv3 sy-msgv4
          raising  &1.
END-OF-DEFINITION.

* macros for invocation from remote WBO API
* save current message in structure of type gty_message
DEFINE save_current_message.
  &1-id = sy-msgid.
  &1-ty = sy-msgty.
  &1-no = sy-msgno.
  &1-v1 = sy-msgv1.
  &1-v2 = sy-msgv2.
  &1-v3 = sy-msgv3.
  &1-v4 = sy-msgv4.
END-OF-DEFINITION.
DEFINE append_message.
  perform append_cts_message
              using
                 &1
                 &2
                 &3
                 &4
                 &5
                 &6
                 &7
              changing
                 &8.
END-OF-DEFINITION.
DEFINE append_error_message.
  perform append_cts_message
              using
                 &1
                 sctsa_result_nok
                 &2
                 &3
                 &4
                 &5
                 &6
              changing
                 &7.
END-OF-DEFINITION.
DEFINE append_warning_message.
  perform append_cts_message
              using
                 &1
                 'W'
                 &2
                 &3
                 &4
                 &5
                 &6
              changing
                 &7.
END-OF-DEFINITION.
DEFINE append_current_message.                              "#EC NEEDED
  perform append_cts_message
              using
                 sy-msgid
                 sy-msgty
                 sy-msgno
                 sy-msgv1
                 sy-msgv2
                 sy-msgv3
                 sy-msgv4
              changing
                 &1.
END-OF-DEFINITION.
DEFINE append_current_error_message.
  perform append_cts_message
              using
                 sy-msgid
                 sctsa_result_nok
                 sy-msgno
                 sy-msgv1
                 sy-msgv2
                 sy-msgv3
                 sy-msgv4
              changing
                 &1.
END-OF-DEFINITION.
DEFINE dequeue_trkorr.
  call function 'DEQUEUE_E_TRKORR'
    exporting
      trkorr = &1.
END-OF-DEFINITION.
DEFINE dequeue_trkorr_if_filled.
  if &1 <> space.
    call function 'DEQUEUE_E_TRKORR'
      exporting
        trkorr = &1.
  endif.
END-OF-DEFINITION.
DEFINE dequeue_trkorr_conditional.
  if &2 = 'X'.
    call function 'DEQUEUE_E_TRKORR'
      exporting
        trkorr = &1.
  endif.
END-OF-DEFINITION.
